import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../model/action.dart';
import '../model/network.dart';
import '../ports/engines.dart';
import '../ports/rife.dart';
import 'idle.dart';
import 'log.dart';
import 'models.dart';
import 'players.dart';
import 'preferences.dart';
import 'speed_test.dart';

/// Looks for a newer engine once a day, and fetches and tries it while the computer is idle. A better one is used from the next start of RIFE Kit on; nothing that runs is
/// touched. One that computes wrong pictures or takes clearly longer is refused for good.
class EngineUpdates extends ChangeNotifier {
  final Engines _engines;
  final Rife _rife;
  final Models _models;
  final Preferences _preferences;
  final Idle _idle;
  final Log? _log;
  final DateTime Function() _clock;
  EngineUpdates(
    this._engines,
    this._rife,
    this._models,
    this._preferences,
    this._idle,
    this._log, {
    this._clock = DateTime.now,
  });

  static const _automatic = 'updateEngine', _last = 'engine', _used = 'engineInUse';

  /// The trial that has begun: `version`, and `times` that this program ended in the middle of it.
  static const _begun = 'engineTrial';

  /// Once can be a power failure.
  static const _mostTimes = 2;
  static const _between = Duration(days: 1);

  /// An engine that has not said how fast it is after this time never will; the driver compiles its kernels first.
  static const _longest = Duration(minutes: 10);

  /// So many times as long for a frame is clearly slower.
  static const _slower = 1.1;

  /// The version that the next start should run; null: that which came with the program.
  static String? chosen(Preferences preferences) => preferences[_used] as String?;

  bool get automatic => _preferences[_automatic] != false;
  set automatic(bool on) {
    _preferences[_automatic] = on;
    if (on) {
      start();
    } else {
      interrupt();
    }
    notifyListeners();
  }

  /// The engine of this start.
  String get version => _engines.running;

  /// What the last newer engine came to; null: there was none yet.
  EngineTrial? get last => switch (_preferences[_last]) {
    {'trial': final Json trial} => EngineTrial.fromJson(trial),
    _ => null,
  };

  /// What the next start will run.
  String? _taken;

  Timer? _next;
  Completer<void>? _abort;
  bool _waits = false, _disposed = false;

  /// Asks now if that was not done today, else when a day is over.
  Future<void> start() async {
    if (_waits || !automatic || _disposed) return;
    final at = switch (_preferences[_last]) {
      {'at': final String at} => DateTime.tryParse(at),
      _ => null,
    };
    final since = at == null ? _between : _clock().difference(at);
    if (since < _between && !since.isNegative) return _again(_between - since);
    _waits = true;
    await _idle.run(() async {
      if (automatic) await _update();
    });
    _waits = false;
  }

  void _again(Duration after) {
    _next?.cancel();
    if (!_disposed) _next = Timer(after, start);
  }

  Future<void> _update() async {
    final abort = _abort = Completer();
    try {
      final newer = await _engines.newer();
      // What was refused stays so. What was taken is tried again only when it is gone, for example with the cache
      final decided = switch (last) {
        final last? when last.version == newer?.version => last.reason != null || _taken == last.version,
        _ => false,
      };
      if (newer != null && !decided) {
        final candidate = await _engines.fetch(newer, abort: abort.future);
        final times = switch (_preferences[_begun]) {
          {'version': final String version, 'times': final int times} when version == newer.version => times,
          _ => 0,
        };
        final EngineTrial? trial;
        if (times >= _mostTimes) {
          trial = EngineTrial(newer.version, version, reason: 'failed'); // it takes the whole computer down
        } else {
          if (!abort.isCompleted) _preferences[_begun] = {'version': newer.version, 'times': times + 1};
          await _preferences.written;
          trial = await _try(newer.version, candidate, abort);
        }
        _preferences[_begun] = null;
        if (trial == null || _disposed) {
          _log?.add('kit', 'engine ${newer.version}: not decided, the next start tries it again');
          return;
        }
        _log?.add('kit', 'engine: $trial');
        if (trial.reason == null) _preferences[_used] = _taken = trial.version;
        _preferences[_last] = {'trial': trial.json};
      }
      if (_disposed) return;
      _preferences[_last] = {...?_preferences[_last] as Json?, 'at': _clock().toIso8601String()};
    } on EngineException catch (e) {
      if (e.code != 'cancelled') _log?.add('kit', 'no newer engine: $e');
    } finally {
      _abort = null;
      _again(_between);
    }
    notifyListeners();
  }

  /// The two in turn, twice, so that a clock that falls or rises meanwhile counts for both. null: something came between.
  Future<EngineTrial?> _try(String version, Rife candidate, Completer<void> abort) async {
    final network = _models.current, model = network?.id;
    if (network == null || model == null) return null;
    final late = Timer(_longest, () {
      if (!abort.isCompleted) abort.complete();
    });
    EngineTrial refused(String reason) => EngineTrial(version, this.version, reason: reason);
    var processor = false, settled = true;
    final times = {candidate: <String, double>{}, _rife: <String, double>{}};
    final bool? plays;
    try {
      for (final engine in [candidate, _rife, candidate, _rife]) {
        final Json result;
        try {
          result = await engine.run('device.presets', {'model': model, 'extent': 'brief'}, abort: abort.future);
        } on RifeException catch (e) {
          if (!late.isActive) return refused('failed');
          if (e.code == 'cancelled' || e.code == 'device_busy' || engine == _rife) return null;
          _log?.add('kit', 'engine $version: $e');
          return refused(e.code == 'wrong_picture' ? 'wrong_picture' : 'failed');
        }
        if (abort.isCompleted) return null;
        settled &= result['settled'] != false;
        // It cannot use the GPU that the one before uses
        if (engine == candidate) {
          processor = result['processor'] == true;
        } else if (processor && result['processor'] != true) {
          return refused('failed');
        }
        for (final MapEntry(key: level, value: ms) in SpeedTest.meansOf(result).entries) {
          times[engine]!.update(level, (before) => math.min(before, ms), ifAbsent: () => ms);
        }
      }
      plays = await _plays(version, network, abort.future);
      if (!late.isActive) return refused('failed');
    } finally {
      late.cancel();
    }
    if (plays == null) return null;
    final before = times[_rife]!, after = times[candidate]!;
    final level = before.keys.where(after.containsKey).lastOrNull;
    if (level == null || !plays) return refused('failed');
    final slower = SpeedTest.ratio(before, after) > _slower;
    // Others used the GPU meanwhile: enough to see that it is as fast, not to refuse it for good
    if (slower && !settled) return null;
    return EngineTrial(
      version,
      this.version,
      reason: slower ? 'slower' : null,
      beforeMs: before[level],
      afterMs: after[level],
      level: level,
    );
  }

  /// Whether films get new frames from the engine [version] where the one before makes them, too. null: something came between.
  Future<bool?> _plays(String version, Network model, Future<void> abort) async {
    Future<String?> wrong(String engine) async {
      try {
        await _engines.play(engine, model, players: Players.knownIn(_preferences).isNotEmpty, abort: abort);
        return null;
      } on EngineException catch (e) {
        _log?.add('kit', 'engine $engine: $e');
        return e.code;
      }
    }

    final newer = await wrong(version);
    if (newer != 'not_loaded') return newer == null ? true : null;
    return switch (await wrong(this.version)) {
      null => false,
      'not_loaded' => true, // no fault of the newer one
      _ => null,
    };
  }

  /// A film or a job needs the GPU.
  void interrupt() {
    if (_abort case final abort? when !abort.isCompleted) {
      abort.complete();
      if (_preferences[_begun] != null) _preferences[_begun] = null;
    }
  }

  /// The engine of this start has failed with [code]. If it does not run at all, and came as an update, the next start has the one of this program again.
  void failed(String code) {
    if (chosen(_preferences) != version || !const {'program_missing', 'internal'}.contains(code)) return;
    final trial = EngineTrial(version, last?.before ?? '', reason: 'failed');
    _log?.add('kit', 'engine: $trial');
    _preferences[_used] = _taken = null;
    _preferences[_last] = {...?_preferences[_last] as Json?, 'trial': trial.json};
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _next?.cancel();
    interrupt();
    super.dispose();
  }
}

/// A newer engine beside the one before, on this computer.
class EngineTrial {
  final String version, before;

  /// Why the one before stays: `wrong_picture`, `slower`, `failed`; null: the newer one is used.
  final String? reason;

  /// Milliseconds for a new frame of 1080p at [level]; null where it came to no times.
  final double? beforeMs, afterMs;
  final String? level;
  const EngineTrial(this.version, this.before, {this.reason, this.beforeMs, this.afterMs, this.level});
  EngineTrial.fromJson(Json json)
    : this(
        json['version']! as String,
        json['before']! as String,
        reason: json['reason'] as String?,
        beforeMs: (json['before_ms'] as num?)?.toDouble(),
        afterMs: (json['after_ms'] as num?)?.toDouble(),
        level: json['level'] as String?,
      );
  Json get json => {
    'version': version,
    'before': before,
    'reason': ?reason,
    'before_ms': ?beforeMs,
    'after_ms': ?afterMs,
    'level': ?level,
  };

  @override
  String toString() => [
    reason == null ? '$before is followed by $version' : '$before stays, $version: $reason',
    if (beforeMs != null)
      'before ${beforeMs!.toStringAsFixed(2)} ms, after ${afterMs!.toStringAsFixed(2)} ms at $level',
  ].join(', ');
}
