import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../model/action.dart';
import 'folders.dart';

/// The files of one engine: that which came with this program, in `tools` and `player`, or a newer one in a folder of its own.
class EngineFolder {
  /// `rife`, and the library that our mpv opens.
  final String program, library;

  /// null: not known, as in a program that was not packed.
  final String? version;

  /// For `rife`: where it finds what only the first one has beside it.
  final Map<String, String> environment;

  EngineFolder.shipped(Folders folders)
    : program = folders.tool('rife', 'tools'),
      library = p.join(folders.program, 'player', _library),
      version = _textOf(File(p.join(folders.program, 'tools', 'version'))),
      environment = folders.environment;

  EngineFolder._(Folders folders, String this.version)
    : program = p.join(placeOf(folders, version), p.basename(folders.tool('rife', ''))),
      library = p.join(placeOf(folders, version), _library),
      environment = {
        ...folders.environment,
        'RIFE_MODELS': p.join(folders.program, 'tools', 'models'),
        if (File(folders.tool('ffmpeg', 'tools')) case final ffmpeg when ffmpeg.existsSync())
          'RIFE_FFMPEG': ffmpeg.path,
      };

  static final _library = Platform.isWindows ? 'rife.dll' : 'librife.so';

  static String? _textOf(File file) => file.existsSync() ? file.readAsStringSync().trim() : null;

  /// In a portable folder right beside `user`, where `rife` looks for it from its own folder (docs/cli.md of rife.cpp).
  static String placeOf(Folders folders, String version) => folders.portable
      ? p.join(folders.program, '$_start$version')
      : p.join(folders.cache, 'engines', '$_start$version');
  // An older Kit sharing these settings looks for engine-<version> without consulting the signed list again.
  static const _start = 'engine2-';

  /// The engine [version] if it is there, whole, and newer than the one that came with this program.
  static EngineFolder? find(Folders folders, String? version) {
    final shipped = EngineFolder.shipped(folders).version;
    if (version == null || shipped == null || !fits(version, shipped)) return null;
    return isWhole(placeOf(folders, version), version) ? EngineFolder._(folders, version) : null;
  }

  /// Whether a program made for [present] can work with [version] and gains by it: our mpv is built against `rife.h`, which only stays the same while
  /// the first two numbers do.
  static bool fits(String version, String present) {
    final a = _numbers(version), b = _numbers(present);
    return a != null && b != null && a[0] == b[0] && a[1] == b[1] && a[2] > b[2];
  }

  static List<int>? _numbers(String version) =>
      RegExp(r'^\d{1,6}\.\d{1,6}\.\d{1,6}$').hasMatch(version) ? version.split('.').map(int.parse).toList() : null;

  /// Whether every file of its list files.json is there with its size.
  static bool isWhole(String folder, String version) {
    try {
      final list = jsonDecode(File(p.join(folder, 'files.json')).readAsStringSync()) as Json;
      final files = list['files']! as Json;
      return list['version'] == version &&
          files.isNotEmpty &&
          files.entries.every((file) => File(p.join(folder, file.key)).lengthSync() == (file.value! as Json)['size']);
    } on Exception {
      return false;
    }
  }

  /// A lock between the programs that are open on the same folders; null: another one has it. The system takes it back when a program ends, however it ends.
  static RandomAccessFile? lock(Folders folders, String name, FileLock mode) {
    RandomAccessFile? file;
    try {
      final path = File(p.join(folders.cache, name))..parent.createSync(recursive: true);
      file = path.openSync(mode: FileMode.append);
      return file..lockSync(mode);
    } on FileSystemException {
      file?.closeSync();
      return null;
    }
  }

  /// Says to other programs that the engines are in use.
  static RandomAccessFile? _open;

  /// Deletes the engines but for [used] and the one that came with this program, unless another RIFE Kit is open, which may run one of them.
  static void tidy(Folders folders, String? used) {
    close();
    if (lock(folders, _inUse, FileLock.exclusive) case final alone?) {
      _tidy(folders, used);
      alone.closeSync();
    }
    _open = lock(folders, _inUse, FileLock.blockingShared);
  }

  /// They are not in use here any more; the end of the program does the same.
  static void close() {
    _open?.closeSync();
    _open = null;
  }

  static const _inUse = 'engines.open';

  static void _tidy(Folders folders, String? used) {
    final all = Directory(p.dirname(placeOf(folders, '')));
    if (!all.existsSync()) return;
    for (final folder in all.listSync().whereType<Directory>()) {
      final name = p.basename(folder.path);
      if (!name.startsWith(_start) || name == '$_start$used') continue;
      try {
        // Windows refuses this while a program of it runs, so that never half of an engine is left
        (name.endsWith(_old) ? folder : folder.renameSync('${folder.path}$_old')).deleteSync(recursive: true);
      } on FileSystemException {
        continue;
      }
    }
  }

  static const _old = '.old';
}
