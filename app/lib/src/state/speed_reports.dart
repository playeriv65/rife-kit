import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../model/action.dart';
import '../ports/reports.dart';
import 'consent.dart';
import 'devices.dart';
import 'preferences.dart';
import 'speed_test.dart';

/// Sends what speed tests found, once a person has said yes to that: each whole test, and a brief look when it differs clearly from what was sent last.
class SpeedReports {
  final Reports _reports;
  final Consent _consent;
  final Preferences _preferences;
  final Devices _devices;

  /// See the reports of `Reporter`.
  final String _program, _platform, _system;
  SpeedReports(
    this._reports,
    this._consent,
    this._preferences,
    this._devices, {
    required this._program,
    required this._platform,
    required this._system,
  }) {
    _consent.addListener(_allowed);
  }

  /// Under which name [Preferences] keeps, for every GPU, which whole test was sent last (`at`) and the last times that were sent (`levels`).
  static const _sent = 'sentSpeeds';

  /// That of the first GPU, as an example of what is sent.
  SpeedTest get test => _devices.speedTest;

  Listenable get changes => _consent;

  late bool _on = _consent.speeds == true;

  /// The first test may be over before somebody has answered.
  void _allowed() {
    final on = _consent.speeds == true;
    if (on == _on) return;
    _on = on;
    if (on) tested(test);
  }

  Json _sentOf(SpeedTest test) => (_preferences[_sent] as Json?)?[test.gpu] as Json? ?? const {};

  /// A whole test, or a brief look, has ended.
  void tested(SpeedTest test) {
    if (_consent.speeds != true) return;
    final sent = _sentOf(test);
    if (test.testedAt != sent['at']) {
      unawaited(_send(test, brief: false));
    } else if (test.looked case final now? when SpeedTest.differs(sent['levels'] as Json? ?? const {}, now)) {
      unawaited(_send(test, brief: true));
    }
  }

  /// All that goes along; null before a test. Named one by one, so that nothing else can slip in.
  Json? contentOf(SpeedTest test, {bool brief = false}) {
    final report = test.report;
    if (report == null || test.testedAt == null) return null;
    final device = _devices.deviceOf(test);
    final before = brief ? null : test.before, of = brief ? null : test.of;
    return {
      'format': 1,
      'kind': 'speed',
      'platform': _platform,
      'system': _system,
      'program': _program,
      'engine': ?of?['engine'] ?? test.version,
      'model': ?test.model,
      'device': ?test.gpu,
      'driver': ?of?['driver'] ?? device?.driver,
      'features': [
        for (final feature in device?.features ?? const [])
          {'id': feature.id, 'present': feature.present, 'use': feature.use.code, 'value': feature.value},
      ],
      'extent': brief ? 'brief' : 'whole',
      'sizes': _times(brief ? (report['now']! as Json)['sizes'] : report['sizes']),
      if (before != null)
        'before': {'engine': before['engine'], 'driver': before['driver'], 'sizes': _times(before['sizes'])},
      'rates': ?(test.rates ?? test.now)?.json,
      'settled': report['settled'] != false,
      'busy': test.busy,
    };
  }

  static List<Json> _times(Object? sizes) => [
    for (final size in (sizes! as List).cast<Json>())
      {
        'lines': size['lines'],
        'items': [
          for (final item in (size['items']! as List).cast<Json>())
            {
              for (final name in const ['level', 'gpu_mean_ms', 'gpu_p99_ms']) name: item[name],
            },
        ],
      },
  ];

  Future<void> _send(SpeedTest test, {required bool brief}) async {
    try {
      await _devices.loading;
      final content = contentOf(test, brief: brief), at = test.testedAt;
      if (content == null || _consent.speeds != true) return;
      final levels = test.looked ?? const {};
      await _reports.send(jsonEncode(content), speed: true);
      _preferences[_sent] = {
        ...?_preferences[_sent] as Json?,
        '${test.gpu}': {'at': at, 'levels': levels},
      };
    } on ReportException {
      // The next test sends again; nobody waits for this
    }
  }

  void dispose() => _consent.removeListener(_allowed);
}
