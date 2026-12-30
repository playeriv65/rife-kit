// When work in the background may begin: on mains power, while other programs leave the processor alone.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:rife_panel/src/desktop/desktop_computer.dart';

void main() {
  late Directory root;
  setUp(() => root = Directory.systemTemp.createTempSync());
  tearDown(() => root.deleteSync(recursive: true));
  void write(String path, String text) => File(p.join(root.path, path))
    ..createSync(recursive: true)
    ..writeAsStringSync(text);

  /// The processor is [busy] percent of the time at work while it is watched.
  Future<bool> free(int busy) async {
    write('proc/stat', 'cpu  100 0 0 900 0 0 0 0 0 0\ncpu0 1 1 1 1\n');
    final answer = LinuxComputer(root: root.path, watched: const Duration(milliseconds: 1)).free;
    await null;
    write('proc/stat', 'cpu  ${100 + busy} 0 0 ${1000 - busy} 0 0 0 0 0 0\ncpu0 1 1 1 1\n');
    return answer;
  }

  test('other work, and the battery, are reasons to wait', () async {
    expect((await free(5), await free(40)), (true, false));
    write('sys/class/power_supply/hidpp_battery_0/status', 'Discharging\n');
    write('sys/class/power_supply/hidpp_battery_0/scope', 'Device\n');
    expect(await free(5), isTrue, reason: 'the battery of a mouse');
    write('sys/class/power_supply/BAT0/status', 'Discharging\n');
    expect(await free(5), isFalse);
    write('sys/class/power_supply/BAT0/status', 'Charging\n');
    expect(await free(5), isTrue);
  });

  test('this system answers', () async => expect(await DesktopComputer.find()!.free, isA<bool>()));
}
