// New frames of a real engine in our mpv and, on Windows, as the plugin of a player. RIFE_KIT: a folder with `tools` and `player` as in the packages; without it nothing runs.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:rife_panel/src/desktop/engine_folder.dart';
import 'package:rife_panel/src/desktop/folders.dart';
import 'package:rife_panel/src/desktop/playback_trial.dart';
import 'package:rife_panel/src/desktop/process_rife.dart';
import 'package:rife_panel/src/model/network.dart';
import 'package:rife_panel/src/ports/engines.dart';

void main() {
  final kit = Platform.environment['RIFE_KIT'];
  test(
    'an engine that cannot be loaded where films play is found out',
    () async {
      final cache = Directory.systemTemp.createTempSync('trial 试');
      addTearDown(() => cache.deleteSync(recursive: true));
      final folders = Folders(program: kit!, settings: cache.path, cache: cache.path);
      final engine = EngineFolder.shipped(folders);
      final models = (await ProcessRife.of(engine).run('model.list', const {}))['items']! as List;
      final model = Network.fromJson((models.first as Map).cast());
      final said = <String>[];
      Future<void> play() => PlaybackTrial(folders, engine, said.add).run(model, inPlayers: Platform.isWindows);
      await play().catchError((Object e) => fail('$e\n${said.join('\n')}'));
      expect(Directory(p.join(cache.path, 'engines.trial')).existsSync(), isFalse);

      for (final library in [engine.library, if (Platform.isWindows) p.join(kit, 'tools', 'players', 'rifecpp.dll')]) {
        final file = File(library), whole = file.readAsBytesSync();
        file.writeAsStringSync('no library');
        try {
          await expectLater(play(), throwsA(isA<EngineException>().having((e) => e.code, 'code', 'not_loaded')));
        } finally {
          file.writeAsBytesSync(whole);
        }
      }
      await expectLater(
        PlaybackTrial(folders, engine).run(model, inPlayers: false, abort: Future.value()),
        throwsA(isA<EngineException>().having((e) => e.code, 'code', 'cancelled')),
      );
    },
    skip: kit == null,
    timeout: const Timeout(Duration(minutes: 10)),
  );
}
