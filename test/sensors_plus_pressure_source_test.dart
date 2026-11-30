import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:navipet/data/floor_pressure.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _method = MethodChannel('dev.fluttercommunity.plus/sensors/method');
const _barometer = EventChannel('dev.fluttercommunity.plus/sensors/barometer');

final _wall = DateTime.utc(2026);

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
    recorder = FloorPressureRecorder(
      source: const SensorsPlusPressureSource(),
      store: FloorPressureStore(),
      platform: 'ios',
    );
    addTearDown(recorder.dispose);
  }

  final calls = <MethodCall>[];
  MockStreamHandlerEventSink? sink;
  late final FloorPressureRecorder recorder;
  var now = Duration.zero;
  var _noise = 0;

  /// One plugin event per second: `[hPa, microsecondsSinceEpoch]`.
  Future<void> hold(double hPa, int seconds) async {
    for (var i = 0; i < seconds; i++) {
      now += const Duration(seconds: 1);
      _noise++;
      sink!.success(<double>[
        hPa + (_noise.isEven ? 0.01 : -0.01),
        _wall.add(now).microsecondsSinceEpoch.toDouble(),
      ]);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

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

  test('the recorder measures a stair-sized pressure change in hPa', () async {
    final rig = _Rig();
    rig.recorder.start();
    rig.recorder.confirmFloor('1');
    await rig.hold(1000, 25);
    await rig.hold(1000.47, 40);

    expect(rig.recorder.latestDeltaHpa, closeTo(0.47, 0.03));
  });
}
