import 'dart:async';

import 'package:flutter/foundation.dart';

import '../model/action.dart';
import '../ports/rife.dart';
import 'idle.dart';
import 'log.dart';
import 'preferences.dart';

/// Lets `rife` look for a newer engine once a day, and fetch and try it while the computer is idle. The program does all of that (docs/cli.md, "Engines"); the
/// new engine is used from the next start of RIFE Kit on.
class EngineUpdates extends ChangeNotifier {
  final Rife _rife;
  final Preferences _preferences;
  final Idle _idle;
  final Log? _log;
  final DateTime Function() _clock;
  EngineUpdates(this._rife, this._preferences, this._idle, this._log, {this._clock = DateTime.now});

  static const _automatic = 'updateEngine', _last = 'engine';
  static const _between = Duration(days: 1);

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
  String? get version => _version;
  String? _version;

  /// What the last newer engine came to; null: there was none yet.
  EngineTrial? get last => switch (_preferences[_last]) {
    {'trial': final Json trial} => EngineTrial.fromJson(trial),
    _ => null,
  };

  Timer? _next;
  Completer<void>? _abort;
  bool _waits = false, _disposed = false;

  /// Asks now if that was not done today, else when a day is over.
  Future<void> start() async {
    if (_version == null) {
      try {
        _version = (await _rife.run('actions', const {}))['version'] as String?;
      } on RifeException {
        return; // there is no program that could do anything
      }
      if (_disposed) return;
      notifyListeners();
    }
    if (_waits || !automatic) return;
    final at = switch (_preferences[_last]) {
      {'at': final String at} => DateTime.tryParse(at),
      _ => null,
    };
    final since = at == null ? _between : _clock().difference(at);
    if (since < _between && !since.isNegative) {
      _next?.cancel();
      _next = Timer(_between - since, start);
      return;
    }
    _waits = true;
    await _idle.wait();
    if (automatic) await _update();
    _waits = false;
  }

  Future<void> _update() async {
    final abort = _abort = Completer();
    Json? trial = switch (_preferences[_last]) {
      {'trial': final Json before} => before,
      _ => null,
    };
    try {
      final result = await _rife.run('engine.update', const {}, abort: abort.future);
      if (result['outcome'] != 'current') {
        trial = {...result}..remove('ok');
        _log?.add('kit', 'engine ${EngineTrial.fromJson(trial)}');
      }
    } on RifeException catch (e) {
      // LoggedRife has written why. What was interrupted goes on at the next start
      if (e.code == 'cancelled' || e.code == 'device_busy') return;
    } finally {
      _abort = null;
    }
    if (_disposed) return;
    _preferences[_last] = {'at': _clock().toIso8601String(), 'trial': ?trial};
    notifyListeners();
    _next = Timer(_between, start);
  }

  /// A film or a job needs the GPU.
  void interrupt() {
    if (_abort case final abort? when !abort.isCompleted) abort.complete();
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

  @override
  String toString() => [
    reason == null ? '$before is followed by $version' : '$before stays, $version: $reason',
    if (beforeMs != null)
      'before ${beforeMs!.toStringAsFixed(2)} ms, after ${afterMs!.toStringAsFixed(2)} ms at $level',
  ].join(', ');
}
