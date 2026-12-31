import 'package:rife_panel/src/model/network.dart';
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

  @override
  MemoryRife? first;

  /// Why an engine makes no new frames where films play, by its version; and which had to.
  final Map<String, String> wrong = {};
  final List<String> played = [];
  MemoryEngines(this.running, {this.offered, this.first});

  @override
  Future<void> play(String version, Network model, {required bool players, Future<void>? abort}) async {
    played.add(version);
    if (wrong[version] case final code?) throw EngineException(code, '');
  }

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
