import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart' show Colors;
import 'package:flutter/services.dart' show Uint8List, rootBundle;
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import '../theme/app_theme.dart';
import 'building_highlight.dart';
import 'navigation_models.dart';

/// Visual settings shared by preview and live guidance.
const selectedRouteWidth = 14.0;
const guidanceRouteWidth = 16.0;
const userArrowSize = 64.0;

/// The pet art is 1080px square; this keeps the walking shark ~80px wide.
const sharkMarkerScale = 0.075;
const sharkMarkerAsset = 'assets/images/navipet-open.png';

/// The user's marker during guidance: the pet shark walking with them once
/// its art is loaded, otherwise a heading arrow.
PointAnnotationOptions userArrowOptions(
  NavigationCoordinate position, {
  double? bearing,
  Uint8List? sharkImage,
}) => sharkImage != null
    ? PointAnnotationOptions(
        geometry: Point(
          coordinates: Position(position.longitude, position.latitude),
        ),
        image: sharkImage,
        iconSize: sharkMarkerScale,
        iconAnchor: IconAnchor.BOTTOM,
      )
    : PointAnnotationOptions(
        geometry: Point(
          coordinates: Position(position.longitude, position.latitude),
        ),
        textField: '▲',
        textSize: userArrowSize,
        textRotate: bearing != null && bearing >= 0 ? bearing : 0,
        textColor: AppColors.amber.toARGB32(),
        textHaloColor: AppColors.navy.toARGB32(),
        textHaloWidth: 5,
      );

/// 156px tall: the 52pt destination pin at 3x. The fin tip is at the bottom.
const destinationPinAsset = 'assets/images/destination-pin.png';

/// The platform shows marker images at pixels / screen scale, so the scale
/// follows [pixelRatio] to keep the pin 52pt on every screen.
PointAnnotationOptions destinationPinOptions(
  NavigationCoordinate destination, {
  Uint8List? pinImage,
  double pixelRatio = 3,
}) {
  final geometry = Point(
    coordinates: Position(destination.longitude, destination.latitude),
  );
  return pinImage != null
      ? PointAnnotationOptions(
          geometry: geometry,
          image: pinImage,
          iconSize: pixelRatio / 3,
          iconAnchor: IconAnchor.BOTTOM,
        )
      : PointAnnotationOptions(
          geometry: geometry,
          textField: '◆',
          textSize: 42,
          textColor: AppColors.amber.toARGB32(),
          textHaloColor: AppColors.navy.toARGB32(),
          textHaloWidth: 4,
        );
}

/// Builds a complete camera configuration for a route, replacing any padding
/// left behind by the place sheet before Mapbox calculates the fit.
CameraOptions routeCameraOptions({
  required double bottomInset,
  double pitch = 0,
}) => CameraOptions(
  bearing: 0,
  pitch: pitch,
  padding: MbxEdgeInsets(top: 140, left: 48, bottom: bottomInset, right: 48),
);

/// Everything the flow needs from the map, and nothing else.
abstract interface class NaviMapController {
  Future<void> showPlace(
    NavigationCoordinate coordinate, {
    required String label,
    required double bottomInset,
    NaviDestination? destination,
    bool fitFootprint = true,
  });

  Future<void> showRoute(
    RoutePlan plan, {
    required NavigationCoordinate origin,
    required NaviDestination destination,
    required double bottomInset,
  });

  Future<void> followUser(NavigationCoordinate coordinate, {double? bearing});

  Future<void> showGuidance(
    List<NavigationCoordinate> remaining, {
    required NavigationCoordinate position,
    required NaviDestination destination,
    double? bearing,
  });

  Future<void> clear();
}

class MapboxNaviMapController implements NaviMapController {
  MapboxNaviMapController({
    required MapboxMap map,
    required PolylineAnnotationManager routes,
    required PointAnnotationManager markers,
    required PointAnnotationManager arrowMarkers,
  }) : // Initializing formals would force the private field names into the
       // public constructor signature, making it unusable from other
       // libraries. Same resolution as HttpCampusSearchGateway.
       // ignore: prefer_initializing_formals
       _map = map,
       // ignore: prefer_initializing_formals
       _routes = routes,
       // ignore: prefer_initializing_formals
       _markers = markers,
       // ignore: prefer_initializing_formals
       _arrowMarkers = arrowMarkers,
       _highlight = BuildingHighlight(map.style);

  final MapboxMap _map;
  final PolylineAnnotationManager _routes;
  final PointAnnotationManager _markers;
  final PointAnnotationManager _arrowMarkers;
  final BuildingHighlight _highlight;
  Uint8List? _sharkImage;
  bool _sharkLoadTried = false;
  Uint8List? _pinImage;
  bool _pinLoadTried = false;

  Future<void> restoreStyle() => _highlight.restore();
  bool _guidanceActive = false;
  double _pitch = 0;
  int _pitchRevision = 0;

  /// Updates the camera pitch used by the live map and all future previews.
  /// Keeping it here prevents route fitting from silently undoing 3D mode.
  Future<void> setPitch(double pitch) async {
    final revision = ++_pitchRevision;
    _pitch = pitch;
    final camera = await _map.getCameraState();
    if (revision != _pitchRevision) return;
    await _map.easeTo(
      CameraOptions(
        center: camera.center,
        padding: camera.padding,
        zoom: camera.zoom,
        bearing: camera.bearing,
        pitch: pitch,
      ),
      MapAnimationOptions(duration: 500),
    );
  }

  @override
  Future<void> showPlace(
    NavigationCoordinate coordinate, {
    required String label,
    required double bottomInset,
    NaviDestination? destination,
    bool fitFootprint = true,
  }) async {
    await _clearAnnotations();
    await _leaveGuidance();
    if (destination != null) {
      await _showDestination(destination);
    } else {
      await _markers.create(_marker(coordinate, label));
    }
    final footprint = destination?.footprint;
    if (footprint != null && fitFootprint) {
      final camera = await _map.cameraForCoordinatesPadding(
        footprint.coordinates.map(_point).toList(),
        routeCameraOptions(bottomInset: bottomInset, pitch: _pitch),
        null,
        18,
        null,
      );
      // Malformed or oversized server geometry can make Mapbox fit the entire
      // world. Keep the footprint highlight, but fall back to the known place
      // pin unless the calculated camera remains building-level.
      if (camera.zoom != null && camera.zoom! >= 14) {
        await _map.easeTo(camera, MapAnimationOptions(duration: 600));
        return;
      }
    }
    await _map.easeTo(
      CameraOptions(
        center: _point(coordinate),
        zoom: 17,
        pitch: _pitch,
        padding: MbxEdgeInsets(
          top: 120,
          left: 40,
          bottom: bottomInset,
          right: 40,
        ),
      ),
      MapAnimationOptions(duration: 600),
    );
  }

  @override
  Future<void> showRoute(
    RoutePlan plan, {
    required NavigationCoordinate origin,
    required NaviDestination destination,
    required double bottomInset,
  }) async {
    await _clearAnnotations();
    await _leaveGuidance();

    // Alternates first so the selected route draws on top of them.
    for (var index = 0; index < plan.routes.length; index++) {
      if (index == plan.selectedIndex) continue;
      await _routes.create(_line(plan.routes[index], selected: false));
    }
    await _routes.create(_line(plan.selected, selected: true));

    await _markers.create(_marker(origin, 'Start'));
    await _showDestination(destination);

    final coordinates = plan.selected.coordinates;
    if (coordinates.isEmpty) return;
    final camera = await _map.cameraForCoordinatesPadding(
      [
        ...coordinates,
        ...?destination.footprint?.coordinates,
      ].map(_point).toList(),
      routeCameraOptions(bottomInset: bottomInset, pitch: _pitch),
      null,
      17,
      null,
    );
    await _map.easeTo(camera, MapAnimationOptions(duration: 700));
  }

  @override
  Future<void> followUser(
    NavigationCoordinate coordinate, {
    double? bearing,
  }) async {
    await _map.easeTo(
      CameraOptions(
        center: _point(coordinate),
        zoom: 17.5,
        pitch: _pitch,
        bearing: bearing != null && bearing >= 0 ? bearing : 0,
      ),
      MapAnimationOptions(duration: 500),
    );
  }

  @override
  Future<void> showGuidance(
    List<NavigationCoordinate> remaining, {
    required NavigationCoordinate position,
    required NaviDestination destination,
    double? bearing,
  }) async {
    await _clearAnnotations();
    if (!_guidanceActive) {
      _guidanceActive = true;
      await _map.location.updateSettings(
        LocationComponentSettings(enabled: false),
      );
    }
    if (remaining.length >= 2) {
      await _routes.create(
        PolylineAnnotationOptions(
          geometry: LineString(
            coordinates: remaining
                .map((point) => Position(point.longitude, point.latitude))
                .toList(),
          ),
          lineColor: AppColors.navy.toARGB32(),
          lineBorderColor: Colors.white.toARGB32(),
          lineBorderWidth: 3,
          lineWidth: guidanceRouteWidth,
          lineJoin: LineJoin.ROUND,
        ),
      );
    }
    await _showDestination(destination);
    if (!_sharkLoadTried) {
      _sharkLoadTried = true;
      try {
        final data = await rootBundle.load(sharkMarkerAsset);
        _sharkImage = data.buffer.asUint8List();
      } on Object {
        // No art (or no asset bundle): keep the heading arrow.
      }
    }
    await _arrowMarkers.create(
      userArrowOptions(position, bearing: bearing, sharkImage: _sharkImage),
    );
    await followUser(position, bearing: bearing);
  }

  Future<void> _showDestination(NaviDestination destination) async {
    await _highlight.show(destination.footprint);
    if (!_pinLoadTried) {
      _pinLoadTried = true;
      try {
        final data = await rootBundle.load(destinationPinAsset);
        _pinImage = data.buffer.asUint8List();
      } on Object {
        // No art (or no asset bundle): keep the glyph.
      }
    }
    await _markers.create(
      destinationPinOptions(
        destination.coordinate,
        pinImage: _pinImage,
        pixelRatio:
            PlatformDispatcher.instance.implicitView?.devicePixelRatio ?? 3,
      ),
    );
    await _markers.create(
      _marker(
        destination.coordinate,
        'Destination: ${destination.name}',
        // Bottom-anchored 57pt up: wrapped names grow away from the pin.
        textOffset: [0, -4.4],
        textAnchor: TextAnchor.BOTTOM,
      ),
    );
  }

  @override
  Future<void> clear() async {
    await _clearAnnotations();
    await _highlight.show(null);
    await _leaveGuidance();
  }

  Future<void> _leaveGuidance() async {
    if (_guidanceActive) {
      _guidanceActive = false;
      await _map.location.updateSettings(
        LocationComponentSettings(enabled: true),
      );
    }
  }

  Future<void> _clearAnnotations() async {
    await _routes.deleteAll();
    await _markers.deleteAll();
    await _arrowMarkers.deleteAll();
  }

  PolylineAnnotationOptions _line(
    NavigationRoute route, {
    required bool selected,
  }) => PolylineAnnotationOptions(
    geometry: LineString(
      coordinates: route.coordinates
          .map((point) => Position(point.longitude, point.latitude))
          .toList(),
    ),
    // Navy keeps the route legible over the light campus basemap; yellow is
    // reserved for the primary action and the selected marker.
    lineColor: selected
        ? AppColors.navy.toARGB32()
        : AppColors.faint.toARGB32(),
    lineBorderColor: Colors.white.toARGB32(),
    lineBorderWidth: selected ? 3 : 1,
    lineWidth: selected ? selectedRouteWidth : 5,
    lineJoin: LineJoin.ROUND,
  );

  PointAnnotationOptions _marker(
    NavigationCoordinate at,
    String label, {
    List<double> textOffset = const [0, -1.8],
    TextAnchor? textAnchor,
  }) => PointAnnotationOptions(
    geometry: _point(at),
    textField: label,
    textOffset: textOffset,
    textAnchor: textAnchor,
    textColor: AppColors.navy.toARGB32(),
    textHaloColor: Colors.white.toARGB32(),
    textHaloWidth: 2,
    textSize: 13,
  );

  Point _point(NavigationCoordinate at) =>
      Point(coordinates: Position(at.longitude, at.latitude));
}
