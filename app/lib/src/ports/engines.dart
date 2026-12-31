import 'rife.dart';

/// A newer engine that can be had.
class NewerEngine {
  final String version;
  const NewerEngine(this.version);
}

/// Why there is no newer engine now. [code]: `no_connection`, `untrusted`, `damaged`, `no_room`, `busy` (with another
/// RIFE Kit) or `cancelled`.
class EngineException implements Exception {
  final String code, message;
  const EngineException(this.code, this.message);

  @override
  String toString() => '$code: $message';
}

/// The engines of this program: the one that came with it, and newer ones beside it.
abstract interface class Engines {
  /// The version of the one that runs since the start.
  String get running;

  /// The newest that this program can work with; null: none is newer than [running].
  Future<NewerEngine?> newer();

  /// Puts [engine] beside the others and returns its program. It is on the disk when this is done, whole and as its makers signed it.
  Future<Rife> fetch(NewerEngine engine, {Future<void>? abort});
}
