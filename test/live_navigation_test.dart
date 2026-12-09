import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:navipet/data/navigation_flow_controller.dart';
import 'package:navipet/data/navigation_flow_state.dart';
import 'package:navipet/data/navigation_models.dart';
import 'package:navipet/data/route_progress.dart';
import 'package:navipet/data/travel_mode.dart';

import 'support/flow_fakes.dart' as harness;

const start = NavigationCoordinate(latitude: 33.7840, longitude: -118.1150);
const middle = NavigationCoordinate(latitude: 33.7835, longitude: -118.1148);
const end = harness.hornCoordinate;
const detour = NavigationCoordinate(latitude: 33.7850, longitude: -118.1160);
const farStart = NavigationCoordinate(latitude: 33.78478, longitude: -118.1150);
const farMiddle = NavigationCoordinate(
  latitude: 33.78406,
  longitude: -118.1148,
);
const beforeFarMiddle = NavigationCoordinate(
  latitude: 33.78442,
  longitude: -118.1149,
);

class _SlowGuidanceMap extends harness.RecordingMap {
  final _started = Completer<void>();
  final _release = Completer<void>();
  final bearings = <double?>[];
  bool holdNextDraw = false;

  Future<void> get drawStarted => _started.future;

  void releaseDraw() => _release.complete();

  @override
  Future<void> showGuidance(
    List<NavigationCoordinate> remaining, {
    required NavigationCoordinate position,
    required NaviDestination destination,
    double? bearing,
  }) async {
    bearings.add(bearing);
    await super.showGuidance(
      remaining,
      position: position,
      destination: destination,
      bearing: bearing,
    );
    if (holdNextDraw) {
      holdNextDraw = false;
      _started.complete();
      await _release.future;
    }
  }
}

NavigationRoute route() => const NavigationRoute(
  coordinates: [start, middle, end],
  steps: [
    NavigationStep(
      instruction: 'Start walking',
      distanceMeters: 160,
      durationSeconds: 50,
      maneuver: start,
      maneuverType: 'depart',
    ),
    NavigationStep(
      instruction: 'Continue to Horn Center',
      distanceMeters: 160,
      durationSeconds: 50,
      maneuver: middle,
      maneuverType: 'continue',
    ),
  ],
  distanceMeters: 320,
  durationSeconds: 100,
);

NavigationRoute farRoute() => const NavigationRoute(
  coordinates: [farStart, farMiddle, end],
  steps: [
    NavigationStep(
      instruction: 'Start walking',
      distanceMeters: 80,
      durationSeconds: 80,
      maneuver: farStart,
      maneuverType: 'depart',
    ),
    NavigationStep(
      instruction: 'Continue to Horn Center',
      distanceMeters: 110,
      durationSeconds: 80,
      maneuver: farMiddle,
      maneuverType: 'continue',
    ),
  ],
  distanceMeters: 190,
  durationSeconds: 160,
);

Future<NavigationFlowController> startGuidance({
  harness.FakeRouteGateway? gateway,
  harness.RecordingMap? map,
}) async {
  final controller = harness.build(routes: gateway, map: map)..openSearch();
  await controller.selectPlace(harness.horn);
  await controller.requestDirections();
  await controller.calculateRoute(continueWithUncertain: true);
  await controller.startRoute(continueWithUncertain: true);
  return controller;
}

void main() {
  test('route projection removes traveled geometry and never restores it', () {
    final halfway = projectOntoRoute(route().coordinates, middle);
    expect(
      halfway.remaining.first.latitude,
      closeTo(middle.latitude, 0.000001),
    );
    expect(halfway.remainingMeters, lessThan(120));
    final reversed = projectOntoRoute(
      route().coordinates,
      start,
      minimumProgressMeters: halfway.traveledMeters,
    );
    expect(reversed.traveledMeters, halfway.traveledMeters);
    expect(
      reversed.remaining.first.latitude,
      closeTo(middle.latitude, 0.000001),
    );
  });

  test(
    'live movement advances instructions and redraws remaining route',
    () async {
      final gateway = harness.FakeRouteGateway()..result = farRoute();
      final map = harness.RecordingMap();
      final controller = await startGuidance(gateway: gateway, map: map);
      await controller.onLiveLocation(farStart, accuracyMeters: 5);
      await controller.onLiveLocation(farMiddle, accuracyMeters: 5);
      final active = controller.state as FlowActiveNavigation;
      expect(active.position, farMiddle);
      expect(active.stepIndex, 1);
      expect(
        active.remainingGeometry.first.latitude,
        closeTo(farMiddle.latitude, 0.000001),
      );
      expect(active.remainingMeters, lessThan(farRoute().distanceMeters));
      expect(active.distanceTraveledMeters, greaterThan(0));
      expect(
        map.calls.where((call) => call.startsWith('showGuidance')).length,
        3,
      );
      expect(map.guidancePositions.last, farMiddle);
      expect(
        map.guidanceRoutes.last.first.latitude,
        closeTo(farMiddle.latitude, 0.000001),
      );
    },
  );

  test('a slow map skips stale queued live guidance draws', () async {
    final map = _SlowGuidanceMap();
    final controller = await startGuidance(
      gateway: harness.FakeRouteGateway()..result = farRoute(),
      map: map,
    );
    map.guidancePositions.clear();
    map.holdNextDraw = true;

    final first = controller.onLiveLocation(farStart, accuracyMeters: 5);
    await map.drawStarted;
    final stale = controller.onLiveLocation(beforeFarMiddle, accuracyMeters: 5);
    var latestCompleted = false;
    final latest = controller
        .onLiveLocation(farMiddle, accuracyMeters: 5, bearing: 37)
        .whenComplete(() => latestCompleted = true);

    await Future<void>.delayed(Duration.zero);
    final active = controller.state as FlowActiveNavigation;
    expect(active.position, farMiddle);
    expect(map.guidancePositions, [farStart]);
    expect(latestCompleted, isFalse);
    map.releaseDraw();
    await Future.wait([first, stale, latest]);

    expect(map.guidancePositions, [farStart, farMiddle]);
    expect(map.guidanceRoutes.last, active.remainingGeometry);
    expect(map.bearings.last, 37);
  });

  test('style replay runs in order between live guidance draws', () async {
    final map = _SlowGuidanceMap();
    final controller = await startGuidance(
      gateway: harness.FakeRouteGateway()..result = farRoute(),
      map: map,
    );
    map.bearings.clear();
    map.holdNextDraw = true;

    final first = controller.onLiveLocation(farStart, accuracyMeters: 5);
    await map.drawStarted;
    final beforeReplay = controller.onLiveLocation(
      beforeFarMiddle,
      accuracyMeters: 5,
      bearing: 25,
    );
    final replay = controller.attachMap(map);
    final afterReplay = controller.onLiveLocation(
      farMiddle,
      accuracyMeters: 5,
      bearing: 37,
    );
    map.releaseDraw();
    await Future.wait([first, beforeReplay, replay, afterReplay]);

    expect(map.bearings, [null, 25, null, 37]);
  });

  test('ending guidance skips queued fixes and clears the slow map', () async {
    final map = _SlowGuidanceMap();
    final controller = await startGuidance(
      gateway: harness.FakeRouteGateway()..result = farRoute(),
      map: map,
    );
    map.calls.clear();
    map.guidancePositions.clear();
    map.holdNextDraw = true;

    final first = controller.onLiveLocation(farStart, accuracyMeters: 5);
    await map.drawStarted;
    final stale = controller.onLiveLocation(beforeFarMiddle, accuracyMeters: 5);
    final latest = controller.onLiveLocation(farMiddle, accuracyMeters: 5);
    final end = controller.endRoute();
    map.releaseDraw();
    await Future.wait([first, stale, latest, end]);

    expect(controller.state, isA<FlowIdle>());
    expect(map.guidancePositions, [farStart]);
    expect(map.calls.last, 'clear');
  });

  test('two off-route fixes reroute from the live position', () async {
    final gateway = harness.FakeRouteGateway()..result = route();
    final controller = await startGuidance(gateway: gateway);
    await controller.onLiveLocation(detour, accuracyMeters: 5);
    expect(gateway.calls, 1);
    await controller.onLiveLocation(detour, accuracyMeters: 5);
    await Future<void>.delayed(Duration.zero);
    expect(gateway.calls, 2);
    expect(gateway.lastOrigin, detour);
    expect(
      (controller.state as FlowActiveNavigation).plan.mode,
      TravelMode.walking,
    );
  });

  test('failed reroute keeps guidance and waits before retrying', () async {
    final gateway = harness.FakeRouteGateway()..result = route();
    final controller = await startGuidance(gateway: gateway);
    gateway.error = StateError('offline');
    await controller.onLiveLocation(detour, accuracyMeters: 5);
    await controller.onLiveLocation(detour, accuracyMeters: 5);
    await Future<void>.delayed(Duration.zero);
    expect(
      (controller.state as FlowActiveNavigation).routeNotice,
      contains('Retrying'),
    );
    await controller.onLiveLocation(detour, accuracyMeters: 5);
    expect(gateway.calls, 2);
  });

  test(
    'point-only destination arrives on accurate fixes at the marker',
    () async {
      final gateway = harness.FakeRouteGateway()..result = farRoute();
      final controller = await startGuidance(gateway: gateway);
      await controller.onLiveLocation(
        end,
        accuracyMeters: 5,
        timestamp: DateTime.now(),
      );
      await controller.onLiveLocation(
        end,
        accuracyMeters: 5,
        timestamp: DateTime.now(),
      );
      expect(controller.state, isA<FlowArrived>());
    },
  );

  test('late reroute cannot restore a manually ended trip', () async {
    final gateway = harness.FakeRouteGateway()..result = route();
    final controller = await startGuidance(gateway: gateway);
    gateway.block();
    await controller.onLiveLocation(detour, accuracyMeters: 5);
    await controller.onLiveLocation(detour, accuracyMeters: 5);
    expect(gateway.calls, 2);
    await controller.endRoute();
    gateway.unblock();
    await Future<void>.delayed(Duration.zero);
    expect(controller.state, isA<FlowIdle>());
  });
}
