import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';
import 'package:navipet/data/navi_map_controller.dart';
import 'package:navipet/data/navigation_models.dart';

/// Records calls so flow tests can assert what the map was asked to do.
class RecordingMapController implements NaviMapController {
  final List<String> calls = [];

  @override
  Future<void> showPlace(
    NavigationCoordinate coordinate, {
    required String label,
    required double bottomInset,
    NaviDestination? destination,
    bool fitFootprint = true,
  }) async => calls.add('showPlace:$label:$bottomInset');

  @override
  Future<void> showRoute(
    RoutePlan plan, {
    required NavigationCoordinate origin,
    required NaviDestination destination,
    required double bottomInset,
  }) async => calls.add('showRoute:${destination.name}:${plan.selectedIndex}');

  @override
  Future<void> followUser(
    NavigationCoordinate coordinate, {
    double? bearing,
  }) async => calls.add('followUser');

  @override
  Future<void> showGuidance(
    List<NavigationCoordinate> remaining, {
    required NavigationCoordinate position,
    required NaviDestination destination,
    double? bearing,
  }) async => calls.add('showGuidance');

  @override
  Future<void> clear() async => calls.add('clear');
}

void main() {
  test('route camera replaces stale place-sheet padding', () {
    final camera = routeCameraOptions(bottomInset: 320);

    expect(camera.padding?.top, 140);
    expect(camera.padding?.left, 48);
    expect(camera.padding?.bottom, 320);
    expect(camera.padding?.right, 48);
  });

  test('guidance arrow stays at the user and follows their heading', () {
    const position = NavigationCoordinate(latitude: 33.78, longitude: -118.11);
    final arrow = userArrowOptions(position, bearing: 125);

    expect(arrow.geometry.coordinates.lat, position.latitude);
    expect(arrow.geometry.coordinates.lng, position.longitude);
    expect(arrow.textField, '▲');
    expect(arrow.textRotate, 125);
    expect(arrow.textSize, userArrowSize);
    expect(userArrowSize, greaterThan(42));
    expect(guidanceRouteWidth, greaterThan(selectedRouteWidth));
    expect(selectedRouteWidth, greaterThan(7));
  });

  test('walking shark replaces the arrow once its art is loaded', () {
    const position = NavigationCoordinate(latitude: 33.78, longitude: -118.11);
    final shark = Uint8List.fromList([1, 2, 3]);
    final marker = userArrowOptions(position, bearing: 125, sharkImage: shark);

    expect(marker.geometry.coordinates.lat, position.latitude);
    expect(marker.geometry.coordinates.lng, position.longitude);
    expect(marker.image, shark);
    expect(marker.iconSize, sharkMarkerScale);
    // The shark stays upright; it never spins upside down with the heading.
    expect(marker.iconRotate, isNull);
    expect(marker.textField, isNull);
  });

  const pinAt = NavigationCoordinate(latitude: 33.79, longitude: -118.10);

  test('destination pin art stands on its exact coordinate at 52pt', () {
    final art = File(destinationPinAsset).readAsBytesSync();
    final pixels = ByteData.sublistView(art).getUint32(20); // PNG IHDR height

    for (final ratio in [2.0, 3.0]) {
      final pin = destinationPinOptions(
        pinAt,
        pinImage: art,
        pixelRatio: ratio,
      );

      expect(pin.geometry.coordinates.lat, pinAt.latitude);
      expect(pin.geometry.coordinates.lng, pinAt.longitude);
      expect(pin.image, art);
      expect(pin.iconAnchor, IconAnchor.BOTTOM);
      expect(pin.textField, isNull);
      // The platform shows an image at pixels / screen scale points.
      expect(pixels * pin.iconSize! / ratio, closeTo(52, 0.01));
    }
  });

  test('destination falls back to the glyph without its art', () {
    final pin = destinationPinOptions(pinAt);

    expect(pin.geometry.coordinates.lat, pinAt.latitude);
    expect(pin.textField, '◆');
    expect(pin.textSize, greaterThan(30));
  });

  test('the recording controller satisfies the interface', () async {
    final controller = RecordingMapController();

    await controller.showPlace(
      const NavigationCoordinate(latitude: 33.78, longitude: -118.11),
      label: 'Horn Center',
      bottomInset: 240,
    );
    await controller.clear();

    expect(controller.calls, ['showPlace:Horn Center:240.0', 'clear']);
  });
}
