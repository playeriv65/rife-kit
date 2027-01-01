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
    folder = Directory.systemTemp.createTempSync('engines 引擎');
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
    write('kit/tools/version', '0.2.4\n');
    write('kit/tools/players/potplayer/Lib/x.pyd', 'python');
  });
  tearDown(() async {
    await server.close(force: true);
    EngineFolder.close();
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

  Future<void> publish(
    List<Map<String, Object>> engines, {
    SimpleKeyPair? by,
    int schema = 2,
    int signed = 1000,
    String on = 'files',
  }) async {
    final list = jsonEncode({'schema': schema, 'signed': signed, 'engines': engines});
    final signature = await Ed25519().sign(utf8.encode(list), keyPair: by ?? key);
    served['/$on/engines.json'] = utf8.encode(jsonEncode({'list': list, 'signature': base64.encode(signature.bytes)}));
  }

  NewerEngines engines([String present = '0.2.4']) {
    final all = NewerEngines(folders, present, public, [
      for (final place in const ['files', 'main']) Uri.parse('http://127.0.0.1:${server.port}/$place/engines.json'),
    ]);
    addTearDown(all.close); // before the folder goes, which Windows keeps else
    return all;
  }

  Future<String?> offered() async => (await engines().newer())?.version;

  /// Another RIFE Kit that holds a lock; returns how to end it.
  Future<Future<void> Function()> another(String lock, String mode) async {
    final dart = p.join(Platform.environment['FLUTTER_ROOT']!, 'bin', Platform.isWindows ? 'dart.bat' : 'dart');
    final process = await Process.start(dart, [
      p.join('test', 'support', 'holds.dart'),
      p.join(folders.cache, lock),
      mode,
    ]);
    expect(await process.stdout.transform(utf8.decoder).first, contains('held'));
    return () async {
      await process.stdin.close();
      await process.exitCode;
    };
  }

  Matcher failsWith(String code) => throwsA(isA<EngineException>().having((e) => e.code, 'code', code));

  test('a newer one lies beside the first, whole, and is found at the next start', () async {
    await publish([await release('0.2.5')]);
    final all = engines(), newer = await all.newer();
    expect(newer!.version, '0.2.5');
    await all.fetch(newer);
    final found = EngineFolder.find(folders, '0.2.5')!;
    expect(p.basename(p.dirname(found.program)), isNot('engine-0.2.5'), reason: 'an older Kit shares the cache');
    expect(File(found.program).readAsStringSync(), 'program 0.2.5');
    expect(File(found.library).readAsStringSync(), 'library 0.2.5');
    expect(p.dirname(p.dirname(found.program)), folders.program, reason: '`rife` looks for `user` there');
    expect(File(p.join(p.dirname(found.program), 'players/potplayer/Lib/x.pyd')).existsSync(), isTrue);
    expect(found.environment['RIFE_MODELS'], p.join(folders.program, 'tools', 'models'));
    expect(asked.map((r) => (r.uri.query, r.headers.value('user-agent'))).toSet(), {('', 'RIFE Kit')});

    // A program that came with a newer one uses its own, and the other goes
    write('kit/tools/version', '0.2.6');
    expect(EngineFolder.find(folders, '0.2.5'), null);
    EngineFolder.tidy(folders, null);
    expect(Directory(p.dirname(found.program)).existsSync(), isFalse);
    expect(Directory(p.join(folders.program, 'tools')).existsSync(), isTrue);
  });

  test('every address is asked over its own proxy, also behind a redirect, and none is named when it fails', () async {
    await publish([]);
    served['/main/engines.json'] = served.remove('/files/engines.json')!;
    final proxy = await HttpServer.bind(InternetAddress.loopbackIPv4, 0), over = <Uri>[];
    addTearDown(() => proxy.close(force: true));
    proxy.listen((request) {
      over.add(request.uri);
      request.response
        ..statusCode = 302
        ..headers.set('location', 'http://127.0.0.1:${server.port}/main/engines.json')
        ..close();
    });
    NewerEngines through(int port) => NewerEngines(folders, '0.2.4', public, [
      Uri.parse('http://site.test/engines.json'),
    ], proxy: (address) async => address.host == 'site.test' ? 'PROXY 127.0.0.1:$port' : 'DIRECT');
    expect(await through(proxy.port).newer(), null);
    expect((over.single, asked.single.uri.path), (Uri.parse('http://site.test/engines.json'), '/main/engines.json'));
    final gone = proxy.port;
    await proxy.close(force: true);
    await expectLater(
      through(gone).newer(),
      throwsA(
        isA<EngineException>().having((e) => '$e', 'text', isNot(anyOf(contains('127.0.0.1'), contains('$gone')))),
      ),
    );
  });

  test('one with a file missing is not used', () async {
    await publish([await release('0.2.5')]);
    final all = engines();
    await all.fetch((await all.newer())!);
    File(EngineFolder.find(folders, '0.2.5')!.library).deleteSync();
    expect(EngineFolder.find(folders, '0.2.5'), null);
  });

  test('a signed list for different level names offers no engine', () async {
    for (final schema in [1, 3]) {
      await publish([await release('0.2.5')], schema: schema);
      expect(await offered(), isNull);
    }
  });

  test('only a later one with the same interface is newer', () async {
    await publish([await release('0.2.5'), await release('0.3.0')]);
    expect((await engines('0.2.5').newer(), await engines('0.2.10').newer()), (null, null));
    expect((await engines('0.3.1').newer(), (await engines().newer())!.version), (null, '0.2.5'));
  });

  test('a list of somebody else, or one that was changed, is refused', () async {
    final entry = await release('0.2.5');
    await publish([entry], by: await Ed25519().newKeyPair());
    await expectLater(engines().newer(), failsWith('untrusted'));
    await publish([entry]);
    served['/files/engines.json'] = utf8.encode(
      utf8.decode(served['/files/engines.json']!).replaceAll('0.2.5', '0.2.9'),
    );
    await expectLater(engines().newer(), failsWith('untrusted'));
    served['/files/engines.json'] = utf8.encode('<html>');
    await expectLater(engines().newer(), failsWith('untrusted'));
    served.clear();
    await expectLater(engines().newer(), failsWith('no_connection'));
  });

  test('a package that is not the one of the list leaves nothing behind', () async {
    await publish([await release('0.2.5')]);
    final name = served.keys.firstWhere((name) => name.endsWith(end));
    served[name] = [...served[name]!]..last ^= 1;
    final all = engines(), newer = (await all.newer())!;
    await expectLater(all.fetch(newer), throwsA(isA<EngineException>()));
    expect(EngineFolder.find(folders, '0.2.5'), null);
    expect(Directory(folders.program).listSync().map((e) => p.basename(e.path)), unorderedEquals(['tools', 'user']));
  });

  test('no list from before one that was seen counts, wherever it comes from', () async {
    final bad = await release('0.2.5');
    await publish([bad]);
    expect(await offered(), '0.2.5');
    await publish([], signed: 2000, on: 'main'); // withdrawn, and one place still has the list of before
    expect(await offered(), null);
    served.remove('/main/engines.json');
    await expectLater(engines().newer(), failsWith('untrusted'));
    await publish([bad], signed: 3000);
    expect(await offered(), '0.2.5');
  });

  test('a real signed list from tools/engines.py with the previous schema is ignored', () async {
    // Made by it with a key that is gone
    served['/files/engines.json'] = utf8.encode(
      r'''{"list": "{\n \"schema\": 1,\n \"signed\": 1798676228,\n \"engines\": [\n  {\n   \"version\": \"0.2.3\",\n   \"packages\": {\n    \"windows-x64\": {\n     \"url\": \"https://github.com/playeriv65/rife.cpp/releases/download/v0.2.3/rife.cpp-0.2.3-update-windows-x64.zip\",\n     \"size\": 2,\n     \"sha256\": \"cf945b5236e101dbe0471d5200f28b1ae64f21c1f35bf55fcf40cd0fe42cd8e7\"\n    },\n    \"linux-x64\": {\n     \"url\": \"https://github.com/playeriv65/rife.cpp/releases/download/v0.2.3/rife.cpp-0.2.3-update-linux-x64.tar.gz\",\n     \"size\": 2,\n     \"sha256\": \"6d7ebc44c5bc26207e62f4f628f912e1a0f41ed11764891aa7dd99eab83228e7\"\n    }\n   }\n  }\n ]\n}", "signature": "s8ShCZK9A091Dqo7u1K5pHy4x3yQrTHtv9jh8IOz5KUl4IITmHyDC6hEleDIU0D8xRCxk+A08rPptYGqRtvFAw=="}''',
    );
    public = base64.decode('W6837Bf3n2YI5IxsJh+MaWTfmiMOyVkfwYpxECMUl18=');
    expect(await offered(), isNull);
  });

  test('what another RIFE Kit uses or tries stays, and two never fetch at once', () async {
    await publish([await release('0.2.5')]);
    final end = await another('engines.update', 'exclusive');
    final all = engines(), newer = (await all.newer())!;
    await expectLater(all.fetch(newer), failsWith('busy'));
    await end();
    await all.fetch(newer);
    final close = await another('engines.open', 'shared');
    EngineFolder.tidy(folders, null);
    expect(EngineFolder.find(folders, '0.2.5'), isNotNull);
    await close();
    EngineFolder.tidy(folders, null);
    expect(EngineFolder.find(folders, '0.2.5'), null);
  });
}
