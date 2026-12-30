import 'dart:async';

import '../ports/computer.dart';

/// Lets long work in the background wait until neither a person nor another program needs the computer, one after the other.
class Idle {
  /// null: it counts as free.
  final Computer? _computer;

  /// Whether this program itself has something to do: a film, a job, a test.
  final bool Function() _busy;
  Idle(this._computer, this._busy);

  static const _pause = Duration(minutes: 1);
  bool _disposed = false;
  Timer? _timer;
  Future<void> _last = Future.value();

  /// Done when [work] is; never when the program ends before.
  Future<void> run(Future<void> Function() work) {
    final before = _last;
    final done = () async {
      await before;
      await _wait();
      await work();
    }();
    _last = done.then((_) {}, onError: (_) {});
    return done;
  }

  Future<void> _wait() async {
    while (_disposed || _busy() || !(await _computer?.free ?? true) || _busy()) {
      final over = Completer<void>();
      if (!_disposed) _timer = Timer(_pause, over.complete);
      await over.future;
    }
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
  }
}
