// The questions of the first start: nothing leaves without a yes, a yes sends by itself, and they come once.
//   PICTURES=<folder> CJK_FONT=<font> flutter test test/ui/consent_test.dart      also pictures, in Chinese

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rife_panel/l10n/generated/app_localizations.dart';
import 'package:rife_panel/src/state/log.dart';
import 'package:rife_panel/src/state/preferences.dart';
import 'package:rife_panel/src/ui/app.dart';
import 'package:rife_panel/src/ui/consent_dialog.dart';

import '../support/memory_engines.dart';
import '../support/memory_handheld.dart';
import '../support/memory_log.dart';
import '../support/memory_player.dart';
import '../support/memory_reports.dart';
import '../support/memory_rife.dart';
import '../support/pictures.dart';
import '../support/pinned_files.dart';

void main() {
  late MemoryRife rife;
  late MemoryReports reports;
  late MemoryStore store;
  late MemoryLog lines;
  final app = GlobalKey();
  setUpAll(loadFonts);
  setUp(() {
    rife = MemoryRife();
    reports = MemoryReports();
    store = MemoryStore();
    lines = MemoryLog();
  });

  late L10n l10n;
  Future<void> start(
    WidgetTester tester, {
    Size size = const Size(1200, 1600),
    String language = 'en',
    bool address = true,
    String? video,
    bool crashed = false,
    bool phone = false,
    Stream<String>? handed,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.localesTestValue = [Locale(language)];
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    l10n = lookupL10n(Locale(language));
    if (crashed) Log(lines).start('before');
    await tester.pumpWidget(
      RepaintBoundary(
        key: app,
        child: PanelApp(
          key: UniqueKey(),
          log: Log(lines)..start('test'),
          reports: address ? reports : null,
          platform: 'windows',
          system: 'windows 11',
          rife: rife,
          files: PinnedFiles(),
          player: MemoryPlayer(),
          window: MemoryWindow(),
          preferences: await Preferences.load(store),
          engines: phone ? null : MemoryEngines(rife.version),
          handheld: phone ? MemoryHandheld() : null,
          video: video,
          handed: handed,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.ensureVisible(what);
    await tester.tap(what);
    await tester.pumpAndSettle();
  }

  Future<void> finish(WidgetTester tester, {double slowdown = 1}) async {
    rife.speedTests.last.finishTest(slowdown: slowdown);
    await tester.pumpAndSettle();
  }

  final dialog = find.byType(ConsentDialog);
  Future<void> answer(WidgetTester tester, {bool speeds = false, bool errors = false, bool never = false}) async {
    if (speeds) await tap(tester, find.text(l10n.sendSpeeds));
    if (errors) await tap(tester, find.text(l10n.sendErrors));
    if (never) await tap(tester, find.text(l10n.dontShowAgain));
    await tap(tester, find.text(l10n.goOn));
  }

  testWidgets('nothing ticked: nothing is sent, and it asks until somebody wants no more of it', (tester) async {
    await start(tester, crashed: true);
    expect(dialog, findsOneWidget);
    await finish(tester);
    await answer(tester);
    expect(dialog, findsNothing);
    await start(tester, crashed: true);
    expect(dialog, findsOneWidget);
    await answer(tester, never: true);
    await start(tester, crashed: true);
    expect(dialog, findsNothing);
    rife.speedTests.last.fail('device_failed');
    await tester.pumpAndSettle();
    expect([...reports.speeds, ...reports.sent], isEmpty);
  });

  testWidgets('either yes is an answer, and so is a switch in the settings', (tester) async {
    for (final (speeds, errors) in [(true, false), (false, true)]) {
      store = MemoryStore();
      await start(tester);
      await answer(tester, speeds: speeds, errors: errors);
      await start(tester);
      expect(dialog, findsNothing);
    }
    store = MemoryStore();
    await start(tester);
    await answer(tester);
    await tap(tester, find.byIcon(Icons.settings_outlined));
    await tap(tester, find.text(l10n.sendErrors));
    await tap(tester, find.text(l10n.sendErrors));
    await start(tester);
    expect(dialog, findsNothing);
  });

  testWidgets('a tick counts with the button and not before, each for itself', (tester) async {
    await start(tester);
    await tap(tester, find.text(l10n.sendSpeeds));
    await finish(tester);
    expect(reports.speeds, isEmpty);
    await answer(tester);
    expect((store.values['sendSpeeds'], store.values['sendErrors']), (true, false));
    expect((reports.speeds.length, reports.sent.length), (1, 0));
    await start(tester, crashed: true);
    expect(reports.sent, isEmpty);
  });

  testWidgets('a yes after the first test sends it; later a brief look goes only when it differs', (tester) async {
    await start(tester);
    await finish(tester);
    await answer(tester, speeds: true);
    expect(reports.speeds.single['extent'], 'whole');
    await start(tester);
    await finish(tester, slowdown: 1.1);
    expect(reports.speeds, hasLength(1));
    await start(tester);
    await finish(tester, slowdown: 1.4);
    expect([for (final sent in reports.speeds) sent['extent']], ['whole', 'brief']);
    // The whole test follows it
    await finish(tester, slowdown: 1.4);
    expect([for (final sent in reports.speeds) sent['extent']], ['whole', 'brief', 'whole']);
  });

  testWidgets('what is sent of a speed is what is named, and no more', (tester) async {
    await start(tester);
    await answer(tester, speeds: true);
    await finish(tester);
    final sent = reports.speeds.single;
    expect(sent.keys.toSet(), {
      ...{'format', 'kind', 'platform', 'system', 'program', 'engine', 'model', 'device', 'driver'},
      ...{'features', 'extent', 'sizes', 'rates', 'settled', 'busy'},
    });
    expect(jsonEncode(sent), isNot(contains('uuid')));
  });

  testWidgets('a new engine: the times of before serve, and go along with the new ones', (tester) async {
    await start(tester);
    await answer(tester, speeds: true);
    await finish(tester);
    rife.version = '0.2.3';
    await start(tester);
    expect(rife.speedTests.last.arguments['extent'], 'brief');
    await finish(tester);
    expect(rife.speedTests.last.arguments, isNot(contains('extent')));
    await finish(tester, slowdown: 0.8);
    final sent = reports.speeds.last;
    expect((sent['engine'], (sent['before']! as Map)['engine']), ('0.2.3', '0.1.0'));
    double first(Object? sizes) =>
        ((((sizes! as List).first as Map)['items'] as List).first as Map)['gpu_mean_ms'] as double;
    expect(first(sent['sizes']) / first((sent['before']! as Map)['sizes']), closeTo(0.8, 0.01));
  });

  testWidgets('somebody from an earlier version is asked once, and the yes of then stays', (tester) async {
    store = MemoryStore({'sendSpeeds': true, 'open_with': 'player'});
    await start(tester);
    expect(dialog, findsOneWidget);
    await answer(tester);
    expect((store.values['sendSpeeds'], store.values['sendErrors']), (true, false));
  });

  testWidgets('a film comes first, and then the next start asks', (tester) async {
    await start(tester, video: '/v/a.mkv');
    expect(dialog, findsNothing);
    final films = StreamController<String>();
    await start(tester, handed: films.stream);
    expect(dialog, findsOneWidget);
    films.add('/v/a.mkv');
    await tester.pumpAndSettle();
    expect(dialog, findsNothing);
    await start(tester);
    expect(dialog, findsOneWidget);
  });

  testWidgets('a program without an address for reports does not ask', (tester) async {
    await start(tester, address: false);
    expect(dialog, findsNothing);
  });

  for (final (name, size, letters) in [
    ('wide', const Size(1280, 800), 1.0),
    ('phone', const Size(390, 844), 1.0),
    ('small phone, large letters', const Size(320, 568), 2.0),
  ]) {
    testWidgets('pictures, $name', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = letters;
      Future<void> picture(String what) => takePicture(tester, app, '$name, $what');
      await start(tester, size: size, language: 'zh', phone: name != 'wide');
      await picture('1 first start');
      await tap(tester, find.text(l10n.sentContent));
      await picture('2 what is sent');
      await tap(tester, find.text(l10n.close));
      await finish(tester);
      await answer(tester, speeds: true);
      rife.version = '0.2.3';
      store.values['engine'] = {
        'at': DateTime.now().toIso8601String(),
        'trial': {
          ...{'version': '0.2.3', 'before': '0.1.0', 'before_ms': 9.12, 'after_ms': 7.98, 'level': '720-5'},
        },
      };
      await start(tester, size: size, language: 'zh', phone: name != 'wide');
      await finish(tester);
      await finish(tester, slowdown: 0.875);
      await tap(tester, find.byIcon(Icons.settings_outlined));
      await picture('3 settings');
    });
  }
}
