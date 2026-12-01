import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One barometer reading from the platform (iOS Core Motion `CMAltimeter`,
/// Android `Sensor.TYPE_PRESSURE`).
class PressureReading {
  const PressureReading({required this.hPa, required this.timestamp});

  final double hPa;
  final DateTime timestamp;
}

enum PressureFailure {
  /// No barometer on this device or platform.
  sensorMissing,

  /// The OS refused motion/sensor access (iOS Motion & Fitness switch).
  denied,

  /// Anything else the sensor stream reported.
  error,
}

class PressureUnavailable implements Exception {
  const PressureUnavailable(this.failure, [this.detail]);

  final PressureFailure failure;
  final String? detail;
}

abstract interface class PressureSource {
  /// Emits readings; errors are [PressureUnavailable].
  Stream<PressureReading> readings();
}

class SensorsPlusPressureSource implements PressureSource {
  const SensorsPlusPressureSource();

  @override
  Stream<PressureReading> readings() {
    return barometerEventStream(samplingPeriod: const Duration(seconds: 1))
        .map((e) => PressureReading(hPa: e.pressure, timestamp: e.timestamp))
        .handleError((Object e) => throw classifyPressureError(e));
  }
}

/// shortcut: iOS reports a denied Motion & Fitness switch as `UNAVAILABLE`
/// with Core Motion's localized text, so denial is matched by message. Confirm
/// the wording on a real device; unmatched text falls back to [PressureFailure.error].
PressureUnavailable classifyPressureError(Object e) {
  if (e is MissingPluginException) {
    return const PressureUnavailable(PressureFailure.sensorMissing);
  }
  if (e is PlatformException) {
    final text = '${e.message ?? ''} ${e.details ?? ''}'.toLowerCase();
    final failure = switch (e.code) {
      'NO_SENSOR' => PressureFailure.sensorMissing,
      _ when text.contains('authoriz') || text.contains('denied') =>
        PressureFailure.denied,
      _ when text.contains('not available') => PressureFailure.sensorMissing,
      _ => PressureFailure.error,
    };
    return PressureUnavailable(failure, e.code);
  }
  return const PressureUnavailable(PressureFailure.error);
}

/// A pressure change against the first reading of the run, tagged with the
/// floor the user confirmed. No absolute pressure, wall-clock time, location
/// or identifier is kept.
class FloorPressureSample {
  const FloorPressureSample({
    required this.floor,
    required this.elapsedMs,
    required this.deltaHpa,
  });

  factory FloorPressureSample.fromJson(Map<String, dynamic> json) =>
      FloorPressureSample(
        floor: json['floor'] as String,
        elapsedMs: json['elapsedMs'] as int,
        deltaHpa: (json['deltaHpa'] as num).toDouble(),
      );

  final String floor;
  final int elapsedMs;
  final double deltaHpa;

  Map<String, dynamic> toJson() => {
    'floor': floor,
    'elapsedMs': elapsedMs,
    'deltaHpa': deltaHpa,
  };
}

class FloorPressureRun {
  const FloorPressureRun({required this.platform, required this.samples});

  factory FloorPressureRun.fromJson(Map<String, dynamic> json) =>
      FloorPressureRun(
        platform: json['platform'] as String,
        samples: [
          for (final s in json['samples'] as List)
            FloorPressureSample.fromJson(s as Map<String, dynamic>),
        ],
      );

  final String platform;
  final List<FloorPressureSample> samples;

  Map<String, dynamic> toJson() => {
    'platform': platform,
    'samples': [for (final s in samples) s.toJson()],
  };
}

class FloorPressureStore {
  static const _key = 'floor_pressure_runs_v1';

  Future<List<FloorPressureRun>> load() async {
    final raw = (await SharedPreferences.getInstance()).getString(_key);
    if (raw == null) return [];
    try {
      return [
        for (final r in jsonDecode(raw) as List)
          FloorPressureRun.fromJson(r as Map<String, dynamic>),
      ];
    } on Object {
      return []; // corrupt measurement data is not worth crashing for
    }
  }
}
