import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;

import '../ports/computer.dart';

/// Asks the system whether work in the background would disturb anybody.
abstract class DesktopComputer implements Computer {
  /// How long the processor is watched.
  final Duration watched;
  const DesktopComputer({this.watched = const Duration(seconds: 2)});

  static Computer? find() => Platform.isWindows
      ? _Windows()
      : Platform.isLinux
      ? const LinuxComputer()
      : Platform.isMacOS
      ? const _Mac()
      : null;

  /// The share of the processor that others may take.
  static const _quiet = 0.15;

  /// Whether it runs on mains power and nobody is using it.
  Future<bool> get _left;

  /// What the processor has spent without work and in all, in units that do not matter.
  ({int idle, int all}) get _spent;

  @override
  Future<bool> get free async {
    if (!await _left) return false;
    final before = _spent;
    await Future<void>.delayed(watched);
    final after = _spent, all = after.all - before.all;
    return all > 0 && 1 - (after.idle - before.idle) / all < _quiet && await _left;
  }
}

class LinuxComputer extends DesktopComputer {
  /// Where the files of the kernel are.
  final String root;
  const LinuxComputer({this.root = '/', super.watched});

  @override
  Future<bool> get _left async {
    final supplies = Directory(p.join(root, 'sys/class/power_supply'));
    if (!supplies.existsSync()) return true;
    String read(FileSystemEntity supply, String name) {
      try {
        return File(p.join(supply.path, name)).readAsStringSync().trim();
      } on FileSystemException {
        return '';
      }
    }

    // `scope` is Device for the battery of a mouse
    return !supplies.listSync().any(
      (supply) => read(supply, 'status') == 'Discharging' && read(supply, 'scope') != 'Device',
    );
  }

  @override
  ({int idle, int all}) get _spent {
    // cpu  user nice system idle iowait irq softirq steal guest guest_nice; the guests are in user and nice already
    final numbers = File(p.join(root, 'proc/stat'))
        .readAsLinesSync()
        .first
        .split(RegExp(' +'))
        .skip(1)
        .take(8)
        .map(int.parse)
        .toList();
    return (idle: numbers[3] + numbers[4], all: numbers.reduce((a, b) => a + b));
  }
}

class _Mac extends DesktopComputer {
  const _Mac();

  @override
  Future<bool> get _left async => !'${(await Process.run('pmset', ['-g', 'batt'])).stdout}'.contains("'Battery Power'");

  static final _self = DynamicLibrary.process();
  static final _host = _self.lookupFunction<Uint32 Function(), int Function()>('mach_host_self');
  static final _statistics = _self
      .lookupFunction<
        Int32 Function(Uint32, Int32, Pointer<Uint32>, Pointer<Uint32>),
        int Function(int, int, Pointer<Uint32>, Pointer<Uint32>)
      >('host_statistics');

  @override
  ({int idle, int all}) get _spent => using((arena) {
    // HOST_CPU_LOAD_INFO: the ticks of user, system, idle, nice
    final ticks = arena<Uint32>(4), count = arena<Uint32>()..value = 4;
    if (_statistics(_host(), 3, ticks, count) != 0) return (idle: 0, all: 0);
    return (idle: ticks[2], all: ticks[0] + ticks[1] + ticks[2] + ticks[3]);
  });
}

final class _LastInput extends Struct {
  @Uint32()
  external int size, time;
}

class _Windows extends DesktopComputer {
  static final _kernel = DynamicLibrary.open('kernel32.dll'), _user = DynamicLibrary.open('user32.dll');
  static final _power = _kernel.lookupFunction<Int32 Function(Pointer<Uint8>), int Function(Pointer<Uint8>)>(
    'GetSystemPowerStatus',
  );
  static final _times = _kernel
      .lookupFunction<
        Int32 Function(Pointer<Uint64>, Pointer<Uint64>, Pointer<Uint64>),
        int Function(Pointer<Uint64>, Pointer<Uint64>, Pointer<Uint64>)
      >('GetSystemTimes');
  static final _ticks = _kernel.lookupFunction<Uint32 Function(), int Function()>('GetTickCount');
  static final _input = _user.lookupFunction<Int32 Function(Pointer<_LastInput>), int Function(Pointer<_LastInput>)>(
    'GetLastInputInfo',
  );
  static final _state = DynamicLibrary.open('shell32.dll')
      .lookupFunction<Int32 Function(Pointer<Int32>), int Function(Pointer<Int32>)>('SHQueryUserNotificationState');

  /// Without mouse and keys for so long, in ms, nobody sits at it.
  static const _pause = 60000;

  @override
  Future<bool> get _left async => using((arena) {
    // SYSTEM_POWER_STATUS: the first byte is 0 on battery; it has 12
    final power = arena<Uint8>(12);
    if (_power(power) != 0 && power[0] == 0) return false;
    final input = arena<_LastInput>()..ref.size = sizeOf<_LastInput>();
    if (_input(input) != 0 && (_ticks() - input.ref.time) & 0xFFFFFFFF < _pause) return false;
    // A film or a game has the whole screen: QUNS_BUSY, QUNS_RUNNING_D3D_FULL_SCREEN, QUNS_PRESENTATION_MODE
    final state = arena<Int32>();
    return _state(state) != 0 || !const {2, 3, 4}.contains(state.value);
  });

  @override
  ({int idle, int all}) get _spent => using((arena) {
    // The time of the kernel has the idle time in it
    final idle = arena<Uint64>(), kernel = arena<Uint64>(), user = arena<Uint64>();
    if (_times(idle, kernel, user) == 0) return (idle: 0, all: 0);
    return (idle: idle.value, all: kernel.value + user.value);
  });
}
