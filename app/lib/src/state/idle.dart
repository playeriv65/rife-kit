import 'dart:async';

import '../ports/computer.dart';

/// Lets long work in the background wait until neither a person nor another program needs the computer.
class Idle {
  /// null: it counts as free.
  final Computer? _computer;

  /// Whether this program itself has something to do: a film, a job, a test.
  final bool Function() _busy;
  Idle(this._computer, this._busy);

  static const _pause = Duration(minutes: 1);
  bool _disposed = false;
  final _pauses = <Timer>{};

  /// Done when the computer is free; never when the program ends before.
  Future<void> wait() async {
    while (_disposed || _busy() || !(await _computer?.free ?? true) || _busy()) {
      final over = Completer<void>();
      if (!_disposed) {
        late final Timer pause;
        _pauses.add(
          pause = Timer(_pause, () {
            _pauses.remove(pause);
            over.complete();
          }),
        );
      }
      await over.future;
    }
  }

  void dispose() {
    _disposed = true;
    for (final pause in _pauses) {
      pause.cancel();
    }
  }
}
