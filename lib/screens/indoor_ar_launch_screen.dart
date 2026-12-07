import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';

import '../data/campus_search_gateway.dart';
import '../data/campus_place.dart';
import '../data/indoor_ar_contract.dart';
import '../data/indoor_ar_launcher.dart';
import '../data/indoor_ar_token_gateway.dart';
import '../data/indoor_floor_coverage.dart';
import '../theme/app_theme.dart';
import '../widgets/sticker.dart';

/// Prepares a Unity AR session and handles its result.
class IndoorArLaunchScreen extends StatefulWidget {
  const IndoorArLaunchScreen({
    super.key,
    required this.launcher,
    required this.destinationId,
    required this.gateway,
    required this.tokenGateway,
    this.request,
    this.now = DateTime.now,
    this.monotonicNow,
    this.cameraStatus = _cameraStatus,
    this.requestCamera = _requestCamera,
    this.openSettings = openAppSettings,
  });

  final IndoorArLauncher launcher;
  final String? destinationId;
  final IndoorArRequest? request;
  final CampusSearchGateway gateway;

  /// Null when the app has no backend session to ask; AR is then unavailable.
  final IndoorArTokenGateway? tokenGateway;
  final DateTime Function() now;
  final Duration Function()? monotonicNow;

  final Future<PermissionStatus> Function() cameraStatus;
  final Future<PermissionStatus> Function() requestCamera;
  final Future<bool> Function() openSettings;

  static Future<PermissionStatus> _cameraStatus() => Permission.camera.status;

  static Future<PermissionStatus> _requestCamera() =>
      Permission.camera.request();

  @override
  State<IndoorArLaunchScreen> createState() => _IndoorArLaunchScreenState();
}

class _IndoorArLaunchScreenState extends State<IndoorArLaunchScreen>
    with WidgetsBindingObserver {
  /// A token this close to expiry could lapse before Unity localises.
  static const _tokenMargin = Duration(minutes: 1);
  static const _cameraOff =
      'Camera access is off. Turn it on in Settings to use AR directions.';
  static const _errorText = {
    'ARCORE_UNSUPPORTED': "This phone doesn't support AR.",
    'UNITY_EXITED': 'AR closed unexpectedly.',
    'BAD_REQUEST': "AR couldn't start.",
    'BAD_RESULT': 'AR returned an unreadable result.',
  };

  IndoorArRequest? _request;
  var _guideToRoom = false;
  var _unavailable = false;
  var _tokenFailed = false;
  String? _placeLookupFailure;
  var _rationale = false;
  var _blocked = false;
  var _exiting = false;
  Completer<void>? _resumeWait;
  int _launchGeneration = 0;
  late final Stopwatch _launchClock = Stopwatch()..start();

  Duration _elapsedNow() => widget.monotonicNow?.call() ?? _launchClock.elapsed;

  bool get _active => mounted && !_exiting;
  bool get _resumed =>
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  static bool _isBackgrounded(AppLifecycleState state) => switch (state) {
    AppLifecycleState.hidden ||
    AppLifecycleState.paused ||
    AppLifecycleState.detached => true,
    _ => false,
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // After the first frame: leaving pops the route, which initState cannot do.
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _releaseResumeWait();
      return;
    }
    if (_isBackgrounded(state)) {
      _launchGeneration++;
    }
  }

  Future<void> _start() async {
    if (!_active) return;
    setState(() {
      _unavailable = false;
      _tokenFailed = false;
      _placeLookupFailure = null;
    });
    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      _leave("AR mode isn't available on this device.");
      return;
    }
    final request = widget.request;
    final id = widget.destinationId?.trim();
    if (request != null) {
      if (request.mapCode != IndoorArRequest.buildMapCode ||
          request.frame != IndoorArRequest.buildFrame ||
          !indoorScanCovered('VEC', request.floor)) {
        setState(() => _unavailable = true);
        return;
      }
      _request = request;
      _guideToRoom = !request.isLocalize;
    } else if (id == null || id.isEmpty) {
      setState(() => _unavailable = true);
      return;
    } else {
      try {
        final place = await widget.gateway.place(id);
        if (!_active) return;
        final indoor = place.indoor;
        if (!indoorScanCovered(place.buildingCode, place.floorNumber)) {
          setState(() => _unavailable = true);
          return;
        }
        if (indoor == null) {
          _request = IndoorArRequest.localize(
            room: place.roomNumber ?? place.title,
            floor: place.floorNumber ?? '',
            mapCode: IndoorArRequest.buildMapCode,
            frame: IndoorArRequest.buildFrame,
          );
          _guideToRoom = false;
        } else {
          _request = IndoorArRequest(
            room: place.roomNumber ?? place.title,
            doorKey: indoor.doorKey,
            floor: indoor.floor,
            position: indoor.position,
            headingDeg: indoor.headingDeg,
            mapCode: indoor.mapCode,
            frame: indoor.frame,
          );
          _guideToRoom = true;
        }
      } on CampusSearchException catch (error) {
        if (_active) {
          setState(() {
            _placeLookupFailure = switch (error.failure) {
              CampusSearchFailure.offline =>
                'Could not load this place. Check your connection and try again.',
              CampusSearchFailure.unauthorized =>
                'Could not verify your account. Sign in again and retry.',
              CampusSearchFailure.api =>
                'Could not load place details. Try again.',
            };
          });
        }
        return;
      } catch (_) {
        if (_active) {
          setState(() {
            _placeLookupFailure = 'Could not load place details. Try again.';
          });
        }
        return;
      }
    }
    await _checkCamera();
  }

  Future<void> _retry() async {
    if (_unavailable || _placeLookupFailure != null) {
      await _start();
    }
  }

  Future<void> _checkCamera() async {
    try {
      final camera = await widget.cameraStatus();
      if (!_active) return;
      if (camera.isGranted) {
        await _launch();
      } else if (camera.isPermanentlyDenied) {
        _blockCamera();
      } else {
        setState(() => _rationale = true);
      }
    } catch (error) {
      _launchFailed(error);
    }
  }

  Future<void> _askForCamera() async {
    if (!_active || !_rationale) return;
    setState(() => _rationale = false);
    try {
      final camera = await widget.requestCamera();
      if (!_active) return;
      if (camera.isPermanentlyDenied) {
        _blockCamera();
      } else if (camera.isGranted) {
        await _launch();
      } else {
        _leave(_cameraOff);
      }
    } catch (error) {
      _launchFailed(error);
    }
  }

  void _blockCamera() {
    setState(() => _blocked = true);
  }

  Future<void> _launch() async {
    while (_active && !_resumed) {
      await (_resumeWait ??= Completer<void>()).future;
    }
    if (!_active) return;
    // Minted now, after the camera step, so it is as fresh as possible and a
    // refused permission never spends one of the 5-per-minute requests.
    final IndoorArResult result;
    try {
      final gateway = widget.tokenGateway;
      if (gateway == null) throw const IndoorArTokenException(0);
      final generation = _launchGeneration;
      final mintWallTime = widget.now();
      final mintStarted = _elapsedNow();
      final token = await gateway.fetch();
      while (_active && !_resumed) {
        await (_resumeWait ??= Completer<void>()).future;
      }
      if (!_active) return;
      // Monotonic elapsed time advances the phone's clock from mint start, so
      // this expiry check inherits any clock skew already present at minting.
      final elapsedWallTime = mintWallTime.add(_elapsedNow() - mintStarted);
      if (generation != _launchGeneration ||
          !token.expiresOn.isAfter(elapsedWallTime.add(_tokenMargin)) ||
          !token.expiresOn.isAfter(widget.now().add(_tokenMargin))) {
        throw const IndoorArTokenException(0);
      }
      final request = _request!.withArToken(token);
      // Checked synchronously before the channel call. shortcut: the platform
      // call itself is asynchronous, so Home pressed in that instant can still
      // reach the native handler; closing it needs a native foreground guard.
      if (!_resumed) throw const IndoorArTokenException(0);
      result = await widget.launcher.launch(request);
    } on IndoorArTokenException {
      if (!_active) return;
      setState(() {
        _unavailable = true;
        _tokenFailed = true;
      });
      return;
    }
    if (!_active) return;
    _leave(_resultText(result));
  }

  void _launchFailed(Object error) {
    if (!_active) return;
    debugPrint('[IndoorAr] launch failed: $error');
    _leave(_errorText['UNITY_EXITED']);
  }

  String? _resultText(IndoorArResult result) => switch (result.status) {
    IndoorArStatus.arrived when _guideToRoom && _signConfirmed(result) =>
      'Found the ${_request!.room} sign. You have arrived.',
    IndoorArStatus.arrived when _guideToRoom && result.checkDistanceM == null =>
      _errorText[IndoorArResult.badResultCode],
    IndoorArStatus.arrived =>
      !_guideToRoom
          ? 'MultiSet localized this area.'
          : 'MultiSet localized this area. Room ${_request!.room} is ${result.checkDistanceM!.toStringAsFixed(1)} m away${result.confidence == null ? '' : ' (confidence ${(result.confidence! * 100).round()}%)'}.',
    IndoorArStatus.localizationFailed =>
      'Could not match this camera view to the VEC map. Try facing a well lit wall, door, or sign.',
    IndoorArStatus.cancelled => null,
    IndoorArStatus.unavailable => 'AR is not included in this build.',
    IndoorArStatus.error =>
      _errorText[result.errorCode] ?? 'AR failed (${result.errorCode}).',
  };

  /// The sign the runtime read is the destination's own, so the arrival holds
  /// with no distance. Any distance it carries is not shown.
  bool _signConfirmed(IndoorArResult result) =>
      _roomKey(result.signRoom ?? '') == _roomKey(_request!.doorKey);

  static String _roomKey(String value) =>
      value.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();

  void _releaseResumeWait() {
    final wait = _resumeWait;
    _resumeWait = null;
    wait?.complete();
  }

  void _cancelAttempt() {
    if (_exiting) return;
    _exiting = true;
    _releaseResumeWait();
  }

  void _leave(String? message) {
    if (!_active) return;
    _cancelAttempt();
    if (message != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
    context.canPop() ? context.pop() : context.go('/map');
  }

  Future<void> _openSettings() async {
    if (!_active) return;
    await widget.openSettings();
    // Back on the map, the next AR tap reads the new setting.
    _leave(null);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cancelAttempt();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) _cancelAttempt();
    },
    child: _scaffold(),
  );

  Widget _scaffold() => Scaffold(
    backgroundColor: NaviColors.shallows,
    appBar:
        _blocked || _rationale || _unavailable || _placeLookupFailure != null
        ? AppBar(
            backgroundColor: NaviColors.shallows,
            surfaceTintColor: Colors.transparent,
            foregroundColor: NaviColors.ink,
            centerTitle: true,
            title: Text('AR mode', style: NaviText.display(22)),
          )
        : null,
    body: Center(child: SingleChildScrollView(child: _content())),
  );

  Widget _content() => _placeLookupFailure != null
      ? _message(
          _placeLookupFailure!,
          action: 'Retry',
          onAction: _retry,
          back: 'Back to map',
          onBack: () => _leave(null),
        )
      : _unavailable
      ? _message(
          _tokenFailed
              ? "Couldn't start AR. Check your connection and try again."
              : "Indoor AR isn't available for this room",
          action: 'Retry',
          onAction: _retry,
          back: 'Back to map',
          onBack: () => _leave(null),
        )
      : _blocked
      ? _message(
          _cameraOff,
          action: 'Open settings',
          onAction: _openSettings,
          back: 'Back to map',
          onBack: () => _leave(null),
        )
      : _rationale
      ? _message(
          _guideToRoom
              ? 'Allow camera access so NaviPet can point toward this room. '
                    'This is a direction to the room, not turn-by-turn guidance.'
              : 'Allow camera access to scan and find your position. '
                    'No door position is saved, so this does not start a route.',
          action: 'Continue',
          onAction: _askForCamera,
          back: 'Not now',
          onBack: () =>
              _leave('AR needs camera access. Tap the AR button to try again.'),
        )
      : const CircularProgressIndicator(color: NaviColors.ink);

  Widget _message(
    String text, {
    required String action,
    required VoidCallback onAction,
    required String back,
    required VoidCallback onBack,
  }) => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SharkTip(text: text),
        const SizedBox(height: 20),
        StickerButton(label: action, onPressed: onAction),
        const SizedBox(height: 8),
        StickerButton.secondary(label: back, onPressed: onBack),
      ],
    ),
  );
}
