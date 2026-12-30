// Newer engines from a list that is signed: what is taken, what is refused, and where it lies.

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:rife_panel/src/desktop/engine_folder.dart';
import 'package:rife_panel/src/desktop/folders.dart';
import 'package:rife_panel/src/desktop/newer_engines.dart';
import 'package:rife_panel/src/ports/engines.dart';

void main() {
  final system = Platform.isWindows ? 'windows-x64' : 'linux-x64';
  final rife = Platform.isWindows ? 'rife.exe' : 'rife', library = Platform.isWindows ? 'rife.dll' : 'librife.so';
  final end = Platform.isWindows ? 'zip' : 'tar.gz';
  late Directory folder;
  late HttpServer server;
  late SimpleKeyPair key;
  late List<int> public;
  late Folders folders;
  final served = <String, List<int>>{};
  final asked = <HttpRequest>[];

  void write(String path, String text) => File(p.join(folder.path, path))
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(text);

  setUp(() async {
    folder = Directory.systemTemp.createTempSync('engines');
    served.clear();
    asked.clear();
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) {
      asked.add(request);
      final data = served[request.uri.path];
      request.response
        ..statusCode = data == null ? 404 : 200
        ..add(data ?? const [])
        ..close();
    });
    key = await Ed25519().newKeyPair();
    public = (await key.extractPublicKey()).bytes;
    folders = Folders(
      program: p.join(folder.path, 'kit'),
      settings: p.join(folder.path, 'kit', 'user'),
      cache: p.join(folder.path, 'kit', 'user', 'cache'),
    );
    write('kit/tools/version', '0.2.2\n');
    write('kit/tools/players/potplayer/Lib/x.pyd', 'python');
  });
  tearDown(() async {
    await server.close(force: true);
    folder.deleteSync(recursive: true);
  });

  /// The release [version], packed as tools/package.py of rife.cpp does it.
  Future<Map<String, Object>> release(String version) async {
    final files = {rife: 'program $version', library: 'library $version', 'players/rife.lua': 'keys'};
    files.forEach((name, text) => write('made/rife.cpp-update/$name', text));
    final listed = {
      for (final MapEntry(:key, :value) in files.entries) key: {'size': value.length, 'sha256': ''},
    };
    write('made/rife.cpp-update/files.json', jsonEncode({'version': version, 'files': listed}));
    final name = 'engine.$end';
    final tar = await Process.run('tar', [
      '-a',
      '-cf',
      name,
      'rife.cpp-update',
    ], workingDirectory: '${folder.path}/made');
    expect(tar.exitCode, 0, reason: '${tar.stderr}');
    final data = File(p.join(folder.path, 'made', name)).readAsBytesSync();
    served['/files/v$version/$name'] = data;
    return {
      'version': version,
      'packages': {
        system: {
          'url': 'http://127.0.0.1:1/releases/download/v$version/$name',
          'size': data.length,
          'sha256': '${sha256.convert(data)}',
        },
      },
    };
  }

  Future<void> publish(List<Map<String, Object>> engines, {SimpleKeyPair? by}) async {
    final list = jsonEncode({'schema': 1, 'engines': engines});
    final signature = await Ed25519().sign(utf8.encode(list), keyPair: by ?? key);
    served['/files/engines.json'] = utf8.encode(
      jsonEncode({'list': list, 'signature': base64.encode(signature.bytes)}),
    );
  }

  NewerEngines engines([String present = '0.2.2']) =>
      NewerEngines(folders, present, public, [Uri.parse('http://127.0.0.1:${server.port}/files/engines.json')]);
  Matcher failsWith(String code) => throwsA(isA<EngineException>().having((e) => e.code, 'code', code));

  test('a newer one lies beside the first, whole, and is found at the next start', () async {
    await publish([await release('0.2.3')]);
    final all = engines(), newer = await all.newer();
    expect(newer!.version, '0.2.3');
    await all.fetch(newer);
    final found = EngineFolder.find(folders, '0.2.3')!;
    expect(File(found.program).readAsStringSync(), 'program 0.2.3');
    expect(File(found.library).readAsStringSync(), 'library 0.2.3');
    expect(p.dirname(p.dirname(found.program)), folders.program, reason: '`rife` looks for `user` there');
    expect(File(p.join(p.dirname(found.program), 'players/potplayer/Lib/x.pyd')).existsSync(), isTrue);
    expect(found.environment['RIFE_MODELS'], p.join(folders.program, 'tools', 'models'));
    expect(asked.map((r) => (r.uri.query, r.headers.value('user-agent'))).toSet(), {('', 'RIFE Kit')});

    // A program that came with a newer one uses its own, and the other goes
    write('kit/tools/version', '0.2.4');
    expect(EngineFolder.find(folders, '0.2.3'), null);
    EngineFolder.tidy(folders, null);
    expect(Directory(p.dirname(found.program)).existsSync(), isFalse);
    expect(Directory(p.join(folders.program, 'tools')).existsSync(), isTrue);
  });

  test('one with a file missing is not used', () async {
    await publish([await release('0.2.3')]);
    final all = engines();
    await all.fetch((await all.newer())!);
    File(EngineFolder.find(folders, '0.2.3')!.library).deleteSync();
    expect(EngineFolder.find(folders, '0.2.3'), null);
  });

  test('only a later one with the same interface is newer', () async {
    await publish([await release('0.2.3'), await release('0.3.0')]);
    expect((await engines('0.2.3').newer(), await engines('0.2.10').newer()), (null, null));
    expect((await engines('0.3.1').newer(), (await engines().newer())!.version), (null, '0.2.3'));
  });

  test('a list of somebody else, or one that was changed, is refused', () async {
    final entry = await release('0.2.3');
    await publish([entry], by: await Ed25519().newKeyPair());
    await expectLater(engines().newer(), failsWith('untrusted'));
    await publish([entry]);
    served['/files/engines.json'] = utf8.encode(
      utf8.decode(served['/files/engines.json']!).replaceAll('0.2.3', '0.2.9'),
    );
    await expectLater(engines().newer(), failsWith('untrusted'));
    served['/files/engines.json'] = utf8.encode('<html>');
    await expectLater(engines().newer(), failsWith('untrusted'));
    served.clear();
    await expectLater(engines().newer(), failsWith('no_connection'));
  });

  test('a package that is not the one of the list leaves nothing behind', () async {
    await publish([await release('0.2.3')]);
    final name = served.keys.firstWhere((name) => name.endsWith(end));
    served[name] = [...served[name]!]..last ^= 1;
    final all = engines(), newer = (await all.newer())!;
    await expectLater(all.fetch(newer), throwsA(isA<EngineException>()));
    expect(EngineFolder.find(folders, '0.2.3'), null);
    expect(Directory(folders.program).listSync().map((e) => p.basename(e.path)), ['tools']);
  });
}
