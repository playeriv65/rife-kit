import '../model/network.dart';
import 'rife.dart';

/// A newer engine that can be had.
class NewerEngine {
  final String version;
  const NewerEngine(this.version);
}

/// Why there is no newer engine now. [code]: `no_connection`, `untrusted`, `damaged`, `no_room`, `busy` (with another
/// RIFE Kit, or a player that runs), `cancelled` or `not_loaded` (no new frames where films play).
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

  /// The one that came with this program; null while that is the one that runs.
  Rife? get first;

  /// The newest that this program can work with; null: none is newer than [running].
  Future<NewerEngine?> newer();

  /// Puts [engine] beside the others and returns its program. It is on the disk when this is done, whole and as its makers signed it.
  Future<Rife> fetch(NewerEngine engine, {Future<void>? abort});

  /// Lets the engine [version], the running one or one that was fetched, make a few new frames where films play: in our mpv, and as the plugin of other players,
  /// some of which are set up from here if [players].
  Future<void> play(String version, Network model, {required bool players, Future<void>? abort});
}
