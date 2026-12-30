import 'package:rife_panel/src/ports/engines.dart';
import 'package:rife_panel/src/ports/rife.dart';

import 'memory_rife.dart';

/// Engines without files.
class MemoryEngines implements Engines {
  @override
  String running;

  /// The newest of the list, and its program.
  MemoryRife? offered;

  /// Why nothing comes.
  String? failure;

  /// How often the list was asked for, and engines were fetched.
  int asked = 0, fetched = 0;
  MemoryEngines(this.running, {this.offered});

  @override
  Future<NewerEngine?> newer() async {
    asked++;
    if (failure case final code?) throw EngineException(code, '');
    return offered == null || offered!.version == running ? null : NewerEngine(offered!.version);
  }

  @override
  Future<Rife> fetch(NewerEngine engine, {Future<void>? abort}) async {
    fetched++;
    return offered!;
  }
}
