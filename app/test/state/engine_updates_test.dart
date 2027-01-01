// A newer engine: tried while the computer is idle, taken for the next start or refused, and never in the way of a film.

import 'package:flutter_test/flutter_test.dart';
import 'package:rife_panel/src/ports/computer.dart';
import 'package:rife_panel/src/ports/rife.dart';
import 'package:rife_panel/src/state/engine_updates.dart';
import 'package:rife_panel/src/state/idle.dart';
import 'package:rife_panel/src/state/models.dart';
import 'package:rife_panel/src/state/players.dart';
import 'package:rife_panel/src/state/preferences.dart';
import 'package:rife_panel/src/state/speed_test.dart';

import '../support/memory_engines.dart';
import '../support/memory_player.dart';
import '../support/memory_rife.dart';

class _Computer implements Computer {
  bool quiet = true;
  @override
  Future<bool> get free async => quiet;
}

void main() {
  final store = <String, Object?>{};
  late MemoryRife old, candidate;
  late MemoryEngines engines;
  late Preferences preferences;
  late EngineUpdates updates;
  final computer = _Computer();
  var time = DateTime(2026, 12, 30);

  Future<void> start() async {
    preferences = await Preferences.load(MemoryStore({...store}));
    final models = Models(old, preferences, () {});
    await models.ready;
    final idle = Idle(computer, () => false);
    updates = EngineUpdates(engines, old, models, preferences, idle, null, clock: () => time);
    addTearDown(updates.dispose);
    addTearDown(idle.dispose);
    updates.start();
    await pumpEventQueue();
  }

  /// Both take their two turns, or as many as there are. [slowdown]: of the newer one.
  Future<void> compare({double slowdown = 1, List<double> noise = const [1, 1], bool settled = true}) async {
    for (final n in noise) {
      candidate.speedTests.last.finishTest(slowdown: slowdown * n, settled: settled);
      await pumpEventQueue();
      old.speedTests.last.finishTest(slowdown: n);
      await pumpEventQueue();
    }
  }

  setUp(() {
    store.clear();
    computer.quiet = true;
    time = DateTime(2026, 12, 30);
    old = MemoryRife()..version = '0.2.2';
    candidate = MemoryRife()..version = '0.2.3';
    engines = MemoryEngines('0.2.2', offered: candidate);
  });

  test('one that is as fast is used from the next start on', () async {
    await start();
    expect(EngineUpdates.chosen(preferences), null);
    await compare(slowdown: 1.05, noise: [1.3, 1]); // the clock of the GPU rose meanwhile
    expect((EngineUpdates.chosen(preferences), updates.version), ('0.2.3', '0.2.2'));
    expect((updates.last!.version, updates.last!.reason), ('0.2.3', null));
    expect(updates.last!.afterMs! / updates.last!.beforeMs!, closeTo(1.05, 0.001));
  });

  test('one that is clearly slower, wrong or broken is refused, and not tried again', () async {
    Future<void> isRefused(String reason) async {
      expect((EngineUpdates.chosen(preferences), updates.last!.reason), (null, reason));
      store['engine'] = {...preferences['engine']! as Map<String, Object?>}..remove('at');
      final fetched = engines.fetched;
      await start();
      expect((engines.fetched, EngineUpdates.chosen(preferences)), (fetched, null));
      store.clear();
    }

    await start();
    await compare(slowdown: 1.2);
    await isRefused('slower');
    for (final (code, reason) in [('wrong_picture', 'wrong_picture'), ('internal', 'failed')]) {
      await start();
      candidate.speedTests.last.fail(code);
      await pumpEventQueue();
      await isRefused(reason);
    }
    await start();
    candidate.speedTests.last.finishTest(onProcessor: true);
    await pumpEventQueue();
    old.speedTests.last.finishTest();
    await pumpEventQueue();
    await isRefused('failed');
  });

  test('one that makes no new frames where films play is refused, unless the one before makes none either', () async {
    engines.wrong['0.2.3'] = 'not_loaded';
    await start();
    await compare();
    expect((EngineUpdates.chosen(preferences), updates.last!.reason), (null, 'failed'));
    expect(engines.played, ['0.2.3', '0.2.2']);
    engines.wrong['0.2.2'] = 'not_loaded';
    await start();
    await compare();
    expect(EngineUpdates.chosen(preferences), '0.2.3');
    // A film came between, or a player was open: the next start decides
    engines.wrong['0.2.3'] = 'cancelled';
    await start();
    await compare();
    expect((EngineUpdates.chosen(preferences), updates.last), (null, null));
  });

  test('a player in which the new engine makes no frames has a working one again, and is left alone', () async {
    final done = <String>[];
    var inside = '0.2.1';
    Object answer(MemoryRife rife, String action) {
      if (action != 'player.list') done.add('$action ${rife.version}');
      if (action == 'player.setup') inside = rife.version;
      if (action == 'player.check') {
        return inside == '0.2.3' ? throw const RifeException('plugin_not_loaded', '') : {'new_frames': 11};
      }
      return {
        'items': [
          {
            ...{'id': 'a', 'name': 'mpv', 'kind': 'mpv', 'state': 'update', 'running': false, 'version': inside},
            'setup': {'model': 'm', 'level': 'smooth', 'start': 'always', 'key': 'TAB', 'status_key': ''},
          },
        ],
      };
    }

    for (final rife in [old, candidate]) {
      rife.players = (action, _, {required dryRun}) => answer(rife, action);
    }
    preferences = await Preferences.load(
      MemoryStore({
        'players': ['a'],
      }),
    );
    final models = Models(candidate, preferences, () {}), test = SpeedTest(candidate, preferences, models);
    final players = Players(candidate, preferences, models, test, engines: MemoryEngines('0.2.3', first: old));
    await players.renew();
    expect((done.last, inside), ('player.check 0.2.3', '0.2.2'));
    done.clear();
    await players.renew();
    expect(done, isEmpty);
    players.dispose();
    test.dispose();
  });

  test('a film ends the trial, and the next start begins it anew', () async {
    await start();
    updates.interrupt();
    await pumpEventQueue();
    expect(candidate.speedTests.single.aborted, isTrue);
    expect((updates.last, preferences['engine']), (null, null));
    await start();
    await compare();
    expect(EngineUpdates.chosen(preferences), '0.2.3');
  });

  test('times of a GPU that others use are no reason to refuse one', () async {
    await start();
    await compare(slowdown: 3, settled: false);
    expect(updates.last, null);
    await start();
    await compare(settled: false);
    expect(EngineUpdates.chosen(preferences), '0.2.3');
  });

  test('nothing is asked before the computer is idle, when it is turned off, or twice a day', () async {
    computer.quiet = false;
    await start();
    expect(engines.asked, 0);
    computer.quiet = true;
    store['updateEngine'] = false;
    await start();
    expect(engines.asked, 0);
    store.clear();
    engines.offered = null;
    await start();
    expect(engines.asked, 1);
    store['engine'] = preferences['engine'];
    time = time.add(const Duration(hours: 23));
    await start();
    expect(engines.asked, 1);
    time = time.add(const Duration(hours: 2));
    await start();
    expect(engines.asked, 2);
  });

  test('one that was taken but is gone is fetched again', () async {
    await start();
    await compare();
    store['engine'] = {...preferences['engine']! as Map<String, Object?>}..remove('at');
    store['engineInUse'] = '0.2.3';
    await start(); // still 0.2.2
    expect(engines.fetched, 2);
  });

  test('players that were set up get the engine of this start, as they were set up', () async {
    final asked = <(String, Map<String, Object>)>[];
    Map<String, Object> player(String id, String state, {bool running = false}) => {
      ...{'id': id, 'name': 'mpv', 'kind': 'mpv', 'state': state, 'running': running, 'version': '0.2.1'},
      'setup': {
        'model': 'rife-4.25-lite-enhanced',
        'level': id == 'd' ? 'unknown-4' : '720/4',
        'start': 'always',
        'key': 'TAB',
        'status_key': '',
      },
    };
    old.players = (action, arguments, {required dryRun}) {
      asked.add((action, arguments));
      return {
        'new_frames': 11,
        'items': switch (arguments['folder']) {
          'a' => [player('a', 'update')],
          'b' => [player('b', 'update', running: true)],
          'c' => [player('c', 'set_up')],
          'd' => [player('d', 'update')],
          _ => const <Object>[],
        },
      };
    };
    preferences = await Preferences.load(
      MemoryStore({
        'players': ['a', 'b', 'c', 'd'],
      }),
    );
    final models = Models(old, preferences, () {});
    final test = SpeedTest(old, preferences, models);
    final players = Players(old, preferences, models, test);
    await players.renew();
    expect(
      [
        for (final (action, arguments) in asked)
          if (action == 'player.setup')
            [
              for (final name in const ['player', 'model', 'level', 'start']) arguments[name],
            ],
      ],
      [
        ['a', 'rife-4.25-lite-enhanced', '720-5', 'always'],
        ['d', 'rife-4.25-lite-enhanced', 'balanced', 'always'],
      ],
    );
    expect(asked.where((one) => !one.$2.containsKey('folder') && one.$1 == 'player.list'), isEmpty);
    players.dispose();
    test.dispose();
  });

  test('one that does not run any more gives way to the one of the program at the next start', () async {
    await start();
    await compare();
    store
      ..['engineInUse'] = '0.2.3'
      ..['engine'] = preferences['engine'];
    engines = MemoryEngines('0.2.3');
    await start();
    updates.failed('no_device'); // no fault of its own
    expect(EngineUpdates.chosen(preferences), '0.2.3');
    updates.failed('program_missing');
    expect(EngineUpdates.chosen(preferences), null);
    expect((updates.last!.version, updates.last!.before, updates.last!.reason), ('0.2.3', '0.2.2', 'failed'));
    // Nor is it tried again
    store
      ..remove('engineInUse')
      ..['engine'] = ({...preferences['engine']! as Map<String, Object?>}..remove('at'));
    engines = MemoryEngines('0.2.2', offered: candidate);
    await start();
    expect((engines.asked, engines.fetched), (1, 0));
    updates.failed('program_missing'); // of the program's own engine
    expect(updates.last!.version, '0.2.3');
  });

  test('one that takes the computer down twice is not tried a third time', () async {
    for (var times = 1; times <= 2; times++) {
      await start();
      expect(candidate.speedTests.length, times);
      store['engineTrial'] = preferences['engineTrial'];
      expect(store['engineTrial'], {'version': '0.2.3', 'times': times});
    }
    await start();
    expect((candidate.speedTests.length, updates.last!.reason), (2, 'failed'));
    // The end of the program is none of these
    store.clear();
    await start();
    updates.interrupt();
    expect(preferences['engineTrial'], null);
  });
}
