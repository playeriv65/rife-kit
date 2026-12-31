import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../model/network.dart';
import '../model/player_status.dart';
import '../model/smoothing.dart';
import '../ports/engines.dart';
import '../ports/rife.dart';
import 'engine_folder.dart';
import 'folders.dart';
import 'mpv_connection.dart';
import 'mpv_host.dart';
import 'process_rife.dart';

/// Lets an engine make a few new frames where films play, without a window.
class PlaybackTrial {
  final Folders _folders;
  final EngineFolder _engine;
  final void Function(String line)? _said;
  const PlaybackTrial(this._folders, this._engine, [this._said]);

  /// With what the driver compiles before.
  static const _longest = Duration(minutes: 2);

  /// See [Engines.play].
  Future<void> run(Network model, {required bool inPlayers, Future<void>? abort}) async {
    final work = Directory(p.join(_folders.cache, 'engines.trial'));
    try {
      if (work.existsSync()) work.deleteSync(recursive: true);
      work.createSync(recursive: true);
      await _inMpv(model, work, abort);
      if (inPlayers) await _inPlayer(model, work, abort);
    } on FileSystemException catch (e) {
      throw EngineException('no_room', '$e');
    } finally {
      try {
        if (work.existsSync()) work.deleteSync(recursive: true);
      } on FileSystemException {
        // A scanner still reads in it; the next trial takes it away
      }
    }
  }

  Future<void> _inMpv(Network model, Directory work, Future<void>? abort) async {
    final mpv = MpvProcess(_folders, _engine);
    if (!mpv.own) return; // that of the system has a plugin which is not from us
    const width = 320, height = 180, size = width * height * 3 ~/ 2;
    final film = File(p.join(work.path, 'film'));
    final frames = Uint8List(24 * size);
    for (var i = 0; i < frames.length; i++) {
      frames[i] = (i + i ~/ size * 4) & 0x7f; // it moves from frame to frame, else there is nothing to make
    }
    film.writeAsBytesSync(frames);
    final address = mpv.address('rife-kit-trial-$pid');
    final Process process;
    try {
      process = await Process.start(mpv.program, [
        '--no-config',
        '--audio=no',
        '--input-terminal=no',
        '--vo=null',
        '--loop-file=inf',
        '--input-ipc-server=$address',
        '--demuxer=rawvideo',
        '--demuxer-rawvideo-w=$width',
        '--demuxer-rawvideo-h=$height',
        '--demuxer-rawvideo-fps=24',
        '--',
        film.path,
      ], environment: _folders.environment);
    } on ProcessException catch (e) {
      throw EngineException('not_loaded', '${mpv.program}: ${e.message}');
    }
    unawaited(process.stdout.drain<void>());
    unawaited(process.stderr.drain<void>());
    var ended = false, cancelled = false;
    final end = process.exitCode.then((_) => ended = true);
    unawaited(
      abort?.then((_) {
        cancelled = true;
        process.kill();
      }),
    );
    final late = Timer(_longest, process.kill);
    MpvConnection? connection;
    try {
      connection = await MpvConnection.open(address, const [], running: () => !ended);
      final complaint = StringBuffer();
      String? error;
      // mpv takes every filter, and only its log says that one could not be made
      unawaited(
        connection.events
            .forEach((event) {
              if (event case {'level': 'error' || 'fatal', 'prefix': final String prefix, 'text': final String text}) {
                complaint.write(text);
                if (prefix == 'user_filter_wrapper') error = '$complaint'.trim();
              }
            })
            .catchError((_) {}, test: (e) => e is IOException),
      );
      final filter = mpv.newFrames('');
      await filter.limit(connection, Preset.smooth.name); // the first to be ready
      const screen = Screen(width: 1920, height: 1080, rate: 60);
      if (!await filter.start(connection, screen, model: model.file!)) error = 'mpv has no such filter';
      while (error == null && !ended) {
        final said = await filter.read(connection);
        if (said.smoothing != null) return;
        error ??= said.error;
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      throw EngineException(cancelled ? 'cancelled' : 'not_loaded', error ?? 'mpv ended without new frames');
    } on IOException {
      throw EngineException(cancelled ? 'cancelled' : 'not_loaded', 'mpv ended without new frames');
    } finally {
      late.cancel();
      process.kill();
      await end;
      await connection?.close();
      if (!Platform.isWindows && File(address).existsSync()) File(address).deleteSync();
    }
  }

  /// The plugin for VapourSynth, in a PotPlayer that is only a folder: `rife` puts VapourSynth and Python in and lets the script run there (docs/cli.md of rife.cpp).
  Future<void> _inPlayer(Network model, Directory work, Future<void>? abort) async {
    final player = Directory(p.join(work.path, 'player'))..createSync();
    File(p.join(player.path, 'PotPlayerMini64.exe')).createSync();
    final rife = ProcessRife(
      _engine.program,
      // By its name alone: on Windows `rife` cannot read every letter of a path from its environment
      environment: {..._engine.environment, 'RIFE_PLAYER_SETTINGS': 'settings.json'},
      folder: work.path,
      said: _said,
    );
    try {
      await rife.run('player.setup', {'player': player.path, 'model': model.id}, abort: abort);
      await rife.run('player.check', {'player': player.path}, abort: abort);
    } on RifeException catch (e) {
      throw EngineException(switch (e.code) {
        'cancelled' => 'cancelled',
        'player_running' => 'busy', // every PotPlayer has the same settings, so `rife` waits for the end of all
        'disk_full' || 'output_unwritable' => 'no_room',
        _ => 'not_loaded',
      }, '$e');
    }
  }
}
