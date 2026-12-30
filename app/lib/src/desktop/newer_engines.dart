import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;

import '../model/action.dart';
import '../ports/engines.dart';
import '../ports/rife.dart';
import 'engine_folder.dart';
import 'folders.dart';
import 'process_rife.dart';

/// Newer engines from the releases of rife.cpp. Its signed list says which there are (docs/release.md there, "Updates of RIFE Kit").
class NewerEngines implements Engines {
  final Folders _folders;
  final String _present;

  /// Ed25519, 32 bytes.
  final List<int> _key;

  /// Of the list, asked in turn. The files that it names lie beside the first one too, in folders named like the releases.
  final List<Uri> _lists;
  final void Function(String line)? _said;
  NewerEngines(this._folders, this._present, this._key, this._lists, {this._said});

  static final _system = Platform.isWindows ? 'windows-x64' : 'linux-x64';
  static const _patience = Duration(seconds: 30);

  /// More than either ever has.
  static const _longestList = 1 << 20, _largest = 200 << 20;

  @override
  String get running => _present;

  /// What the list said last of the newest one.
  ({String version, Uri url, int size, String sha256})? _found;

  @override
  Future<NewerEngine?> newer() async {
    EngineException? wrong;
    for (final address in _lists) {
      try {
        final list = await _signed(await _read(address));
        _found = _newest(list);
        return _found == null ? null : NewerEngine(_found!.version);
      } on EngineException catch (e) {
        wrong = e;
      }
    }
    throw wrong!;
  }

  Future<String> _read(Uri address) async {
    final text = BytesBuilder(copy: false);
    await _download(address, (piece) {
      text.add(piece);
      if (text.length > _longestList) throw EngineException('untrusted', '$address is too long');
    });
    return utf8.decode(text.takeBytes(), allowMalformed: true);
  }

  /// The list in [text], if the one who has the key has signed it.
  Future<Json> _signed(String text) async {
    try {
      final file = jsonDecode(text) as Json;
      final list = file['list']! as String, signature = file['signature']! as String;
      final right = await Ed25519().verify(
        utf8.encode(list),
        signature: Signature(base64.decode(signature), publicKey: SimplePublicKey(_key, type: KeyPairType.ed25519)),
      );
      if (right) return jsonDecode(list) as Json;
    } on Object {
      // Something else than such a list
    }
    throw const EngineException('untrusted', 'the list of engines is not signed with our key');
  }

  ({String version, Uri url, int size, String sha256})? _newest(Json list) {
    if (list['schema'] != 1) return null; // for later programs
    for (final engine in (list['engines']! as List).cast<Json>()) {
      final version = engine['version']! as String;
      if (!EngineFolder.fits(version, _present)) continue;
      if ((engine['packages']! as Json)[_system] case {
        'url': final String url,
        'size': final int size,
        'sha256': final String sha256,
      }) {
        return (version: version, url: Uri.parse(url), size: size, sha256: sha256);
      }
    }
    return null;
  }

  @override
  Future<Rife> fetch(NewerEngine engine, {Future<void>? abort}) async {
    final of = _found!, place = EngineFolder.placeOf(_folders, of.version);
    if (!EngineFolder.isWhole(place, of.version)) {
      final work = Directory('$place.new');
      try {
        if (work.existsSync()) work.deleteSync(recursive: true);
        work.createSync(recursive: true);
        final packed = File(p.join(work.path, 'packed'));
        await _package(of, packed, abort);
        await _unpack(packed, work, place, of.version);
      } on FileSystemException catch (e) {
        throw EngineException('no_room', '$e');
      } finally {
        if (work.existsSync()) work.deleteSync(recursive: true);
      }
    }
    final folder = EngineFolder.find(_folders, of.version);
    if (folder == null) throw EngineException('damaged', 'the engine ${of.version} is not whole');
    return ProcessRife(folder.program, environment: folder.environment, said: _said);
  }

  Future<void> _package(({String version, Uri url, int size, String sha256}) of, File to, Future<void>? abort) async {
    final path = of.url.path.split('/releases/download/');
    final addresses = [if (path.length == 2) _lists.first.resolve(path[1]), of.url];
    for (final address in addresses) {
      try {
        final file = to.openSync(mode: FileMode.write);
        final digest = _Digest(), sum = crypto.sha256.startChunkedConversion(digest);
        var size = 0;
        try {
          await _download(address, (piece) {
            size += piece.length;
            if (size > of.size || size > _largest) {
              throw EngineException('damaged', '$address is larger than the list says');
            }
            sum.add(piece);
            file.writeFromSync(piece);
          }, abort: abort);
        } finally {
          file.closeSync();
        }
        sum.close();
        if (size != of.size || '${digest.value}' != of.sha256) {
          throw EngineException('damaged', '$address is not the file of the list');
        }
        return;
      } on EngineException catch (e) {
        if (e.code == 'cancelled' || address == addresses.last) rethrow;
      }
    }
  }

  /// With the program `tar`, which Windows has since 10 (1803); there it also reads zip files.
  Future<void> _unpack(File packed, Directory work, String place, String version) async {
    final tar = Platform.isWindows ? p.join(Platform.environment['SystemRoot']!, 'System32', 'tar.exe') : 'tar';
    final ProcessResult result;
    try {
      result = await Process.run(tar, ['-xf', packed.path, '-C', work.path]);
    } on ProcessException catch (e) {
      throw EngineException('damaged', '$tar: ${e.message}');
    }
    if (result.exitCode != 0) throw EngineException('damaged', '$tar: ${result.stderr}');
    packed.deleteSync();
    final inside = work.listSync().whereType<Directory>().single;
    if (!EngineFolder.isWhole(inside.path, version)) throw const EngineException('damaged', 'files are missing');
    // Python and VapourSynth for PotPlayer belong to this program and not to the engine
    final runtime = Directory(p.join(_folders.program, 'tools', 'players', 'potplayer'));
    if (runtime.existsSync()) _copy(runtime, p.join(inside.path, 'players', 'potplayer'));
    final old = Directory(place);
    if (old.existsSync()) old.deleteSync(recursive: true);
    inside.renameSync(place);
  }

  static void _copy(Directory from, String to) {
    for (final entry in from.listSync(recursive: true).whereType<File>()) {
      final file = File(p.join(to, p.relative(entry.path, from: from.path)))..parent.createSync(recursive: true);
      entry.copySync(file.path);
    }
  }

  Future<void> _download(Uri address, void Function(List<int> piece) take, {Future<void>? abort}) async {
    final client = HttpClient()
      ..connectionTimeout = _patience
      ..userAgent = 'RIFE Kit';
    var cancelled = false;
    unawaited(
      abort?.then((_) {
        cancelled = true;
        client.close(force: true);
      }),
    );
    try {
      final answer = await (await client.getUrl(address)).close().timeout(_patience);
      if (answer.statusCode != HttpStatus.ok) {
        throw EngineException('no_connection', '$address: status ${answer.statusCode}');
      }
      await answer.timeout(_patience).forEach(take);
      if (cancelled) throw const EngineException('cancelled', 'cancelled');
    } on EngineException {
      rethrow;
    } on FileSystemException {
      rethrow;
    } on Exception catch (e) {
      throw cancelled ? const EngineException('cancelled', 'cancelled') : EngineException('no_connection', '$e');
    } finally {
      client.close(force: true);
    }
  }
}

class _Digest implements Sink<crypto.Digest> {
  late crypto.Digest value;

  @override
  void add(crypto.Digest data) => value = data;

  @override
  void close() {}
}
