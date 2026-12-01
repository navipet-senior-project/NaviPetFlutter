import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:navipet/data/floor_pressure.dart';

const _method = MethodChannel('dev.fluttercommunity.plus/sensors/method');
const _barometer = EventChannel('dev.fluttercommunity.plus/sensors/barometer');

class _Rig {
  _Rig() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_method, (call) async {
      calls.add(call);
      return null;
    });
    messenger.setMockStreamHandler(
      _barometer,
      MockStreamHandler.inline(onListen: (_, sink) => this.sink = sink),
    );
    addTearDown(() {
      messenger.setMockMethodCallHandler(_method, null);
      messenger.setMockStreamHandler(_barometer, null);
    });
  }

  final calls = <MethodCall>[];
  MockStreamHandlerEventSink? sink;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'the source passes the plugin hPa and capture time through unchanged',
    () async {
      final rig = _Rig();
      final readings = <PressureReading>[];
      final sub = const SensorsPlusPressureSource().readings().listen(
        readings.add,
      );
      addTearDown(sub.cancel);
      await Future<void>.delayed(Duration.zero);
      rig.sink!.success(<double>[1013.25, 1234567000.0]);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(readings.single.hPa, 1013.25);
      expect(
        readings.single.timestamp,
        DateTime.fromMicrosecondsSinceEpoch(1234567000),
      );
      // The plugin is asked for 1 Hz, the cadence the 0.30 hPa rule was measured at.
      expect(rig.calls.single.method, 'setBarometerSamplingPeriod');
      expect(rig.calls.single.arguments, 1000000);
    },
  );
}
