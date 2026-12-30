import 'package:flutter_test/flutter_test.dart';
import 'package:rife_panel/src/model/action.dart';
import 'package:rife_panel/src/ports/rife.dart';
import 'package:rife_panel/src/ports/store.dart';
import 'package:rife_panel/src/state/devices.dart';
import 'package:rife_panel/src/state/models.dart';
import 'package:rife_panel/src/state/preferences.dart';

import '../support/contract.dart' as contract;
import '../support/memory_rife.dart';

class _Forgets implements Store {
  @override
  Future<Json> read() async => {};
  @override
  Future<void> write(Json values) async {}
}

Future<Devices> _devices(Rife rife) async {
  final preferences = await Preferences.load(_Forgets());
  final devices = Devices(rife, preferences, Models(rife, preferences, () {}));
  await pumpEventQueue();
  return devices;
}

void main() {
  test('the test finds what a job would use: the processor in place of a GPU with wrong pictures', () async {
    final rife = MemoryRife()..devices.add(contract.processor);
    final devices = await _devices(rife);
    final [gpu, _, processor] = devices.all;
    expect((devices.used, devices.testOf(gpu)), (gpu, devices.speedTest));
    devices.speedTest.run(rates: true);
    await pumpEventQueue();
    expect(rife.speedTests.single.arguments, isNot(contains('device')));
    rife.speedTests.single.finishTest(onProcessor: true);
    await pumpEventQueue();
    expect((devices.speedTest.processor, devices.speedTest.gpu), (true, 'Ryzen 7'));
    expect((devices.used, devices.chosen, devices.testOf(processor)), (processor, processor, devices.speedTest));
    expect(devices.speedTest.rates, isNull);

    // The GPU can still be asked by its number, and has no results from the processor
    final ofGpu = devices.testOf(gpu);
    ofGpu.run();
    await pumpEventQueue();
    expect((ofGpu.processor, ofGpu.sizes.length), (false, 0));
    expect(rife.speedTests.last.arguments['device'], '0');
  });
}
