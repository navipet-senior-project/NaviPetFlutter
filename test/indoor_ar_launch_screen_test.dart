import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:navipet/data/auth_token_provider.dart';
import 'package:navipet/data/campus_search_gateway.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:navipet/data/indoor_ar_contract.dart';
import 'package:navipet/data/indoor_ar_launcher.dart';
import 'package:navipet/data/indoor_ar_token_gateway.dart';
import 'package:navipet/screens/indoor_ar_launch_screen.dart';

import 'support/indoor_ar_fixtures.dart';

import 'package:permission_handler/permission_handler.dart';

const _rationale =
    'Allow camera access so NaviPet can point toward this room. '
    'This is a direction to the room, not turn-by-turn guidance.';
const _scanRationale =
    'Allow camera access to scan and find your position. '
    'No door position is saved, so this does not start a route.';
const _cameraOff =
    'Camera access is off. Turn it on in Settings to use AR directions.';

const _cancelled = IndoorArResult(
  status: IndoorArStatus.cancelled,
  localizationQueries: 0,
  durationMs: 1,
);

IndoorArResult _error(String code) => IndoorArResult(
  status: IndoorArStatus.error,
  errorCode: code,
  localizationQueries: 0,
  durationMs: 1,
);

class _ThrowingLauncher implements IndoorArLauncher {
  @override
  Future<IndoorArResult> launch(IndoorArRequest request) =>
      Future.error(StateError('launch failed'));
}

class _PendingLauncher extends FakeIndoorArLauncher {
  final resultReady = Completer<IndoorArResult>();

  @override
  Future<IndoorArResult> launch(IndoorArRequest request) {
    requests.add(request);
    return resultReady.future;
  }
}

class _Session implements AuthTokenProvider {
  var refreshes = 0;

  @override
  Future<String?> token({bool forceRefresh = false}) async {
    if (forceRefresh) refreshes++;
    return forceRefresh ? 'session-2' : 'session-1';
  }
}

final _mintedBody = jsonEncode({
  'token': 'test-token',
  'expiresOn': '2026-01-01T00:30:00.000Z',
});

/// The map stands in as a page with an AR tap target, so each tap opens the
/// screen fresh, as it does in the app.
class _Harness {
  _Harness({
    IndoorArResult result = _cancelled,
    this.status = PermissionStatus.denied,
    this.camera = PermissionStatus.granted,
    IndoorArLauncher? launcher,
    IndoorArRequest? request,
    String? destinationId = _destinationId,
    Future<http.Response> Function(http.Request)? fetch,
    Future<http.Response> Function(http.Request)? mint,
    DateTime Function()? tokenClock,
    Duration Function()? tokenElapsed,
    Future<PermissionStatus>? pendingStatus,
    Future<PermissionStatus>? pendingPermission,
  }) : fake = FakeIndoorArLauncher(result: result) {
    final activeLauncher = launcher ?? fake;
    router = GoRouter(
      initialLocation: '/map',
      routes: [
        GoRoute(
          path: '/map',
          builder: (context, state) => Scaffold(
            body: TextButton(
              onPressed: () => context.push(
                Uri(
                  path: '/ar',
                  queryParameters: {'destination': ?destinationId},
                ).toString(),
              ),
              child: const Text('map'),
            ),
          ),
        ),
        GoRoute(
          path: '/ar',
          builder: (context, state) => IndoorArLaunchScreen(
            launcher: activeLauncher,
            request: request,
            destinationId: state.uri.queryParameters['destination'],
            gateway: HttpCampusSearchGateway(
              baseUrl: 'https://example.test',
              auth: session,
              client: MockClient((request) async {
                fetchedIds.add(request.url.pathSegments.last);
                return fetch != null
                    ? await fetch(request)
                    : http.Response(_fixture, 200);
              }),
            ),
            tokenGateway: HttpIndoorArTokenGateway(
              baseUrl: 'https://example.test',
              auth: session,
              client: MockClient((request) async {
                mintRequests.add(request);
                return mint != null
                    ? await mint(request)
                    : http.Response(_mintedBody, 200);
              }),
            ),
            now: tokenClock ?? () => DateTime.utc(2026, 1, 1),
            monotonicNow: tokenElapsed,
            cameraStatus: () async {
              statusChecks++;
              return pendingStatus == null ? status : await pendingStatus;
            },
            requestCamera: () async {
              cameraRequests++;
              return pendingPermission == null
                  ? camera
                  : await pendingPermission;
            },
            openSettings: () async {
              settingsOpened++;
              return true;
            },
          ),
        ),
      ],
    );
  }

  final fetchedIds = <String>[];
  final mintRequests = <http.Request>[];
  final session = _Session();
  final FakeIndoorArLauncher fake;
  late final GoRouter router;
  PermissionStatus status;
  PermissionStatus camera;
  var statusChecks = 0;
  var cameraRequests = 0;
  var settingsOpened = 0;

  Future<void> tapAr(WidgetTester tester) async {
    await tester.tap(find.text('map'));
    await tester.pumpAndSettle();
  }

  Future<void> tapArAndContinue(WidgetTester tester) async {
    await tapAr(tester);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
  }

  Future<void> pump(WidgetTester tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
  }
}

const _destinationId = '00000000-0000-4000-8000-000000000119';
final _fixture = File('test/fixtures/vec119_place.json').readAsStringSync();

void main() {
  testWidgets('selected destination uses fetched pose, never the spike door', (
    tester,
  ) async {
    final json = jsonDecode(_fixture) as Map<String, dynamic>;
    final place = json['place'] as Map<String, dynamic>;
    place['id'] = 'another-room';
    place['roomNumber'] = '120';
    place['indoor'] = {
      'mapCode': 'another-map',
      'frame': 'multiset-mapset',
      'doorKey': 'VEC120',
      'floor': '2',
      'position': {'x': 1, 'y': 2, 'z': 3},
      'headingDeg': 90,
    };
    final harness = _Harness(
      status: PermissionStatus.granted,
      destinationId: 'another-room',
      fetch: (_) async => http.Response(jsonEncode(json), 200),
      result: const IndoorArResult(
        status: IndoorArStatus.arrived,
        checkDistanceM: 0.5,
        localizationQueries: 1,
        durationMs: 1,
      ),
    );
    await harness.pump(tester);
    await harness.tapAr(tester);
    expect(harness.fetchedIds, ['another-room']);
    expect(harness.fake.requests.single.toJson(), {
      'schemaVersion': 2,
      'room': '120',
      'mapCode': 'another-map',
      'frame': 'multiset-mapset',
      'doorKey': 'VEC120',
      'floor': '2',
      'position': {'x': 1.0, 'y': 2.0, 'z': 3.0},
      'headingDeg': 90.0,
      'capabilities': ['signArrival'],
      'arToken': {
        'token': 'test-token',
        'expiresOn': '2026-01-01T00:30:00.000Z',
      },
    });
    expect(
      find.text('MultiSet localized this area. Room 120 is 0.5 m away.'),
      findsOneWidget,
    );
  });

  testWidgets('opens AR immediately with camera access', (tester) async {
    final launcher = _PendingLauncher();
    final harness = _Harness(
      status: PermissionStatus.granted,
      launcher: launcher,
    );
    await harness.pump(tester);
    await tester.tap(find.text('map'));
    await tester.pump();

    expect(launcher.requests, hasLength(1));
    expect(find.textContaining('Which floor'), findsNothing);
    expect(find.textContaining('Hold still'), findsNothing);

    launcher.resultReady.complete(_cancelled);
    await tester.pumpAndSettle();
    expect(find.text('map'), findsOneWidget);
  });

  testWidgets('Back during minting ignores the token', (tester) async {
    final mint = Completer<http.Response>();
    final harness = _Harness(
      status: PermissionStatus.granted,
      mint: (_) => mint.future,
    );
    await harness.pump(tester);
    await tester.tap(find.text('map'));
    await tester.pump();
    expect(harness.mintRequests, hasLength(1));

    await tester.pump(const Duration(milliseconds: 350));
    expect(await tester.binding.handlePopRoute(), isTrue);
    await tester.pump();
    expect(
      find.byType(IndoorArLaunchScreen, skipOffstage: false),
      findsOneWidget,
    );
    mint.complete(http.Response(_mintedBody, 200));
    await tester.pumpAndSettle();
    expect(harness.fake.requests, isEmpty);
    expect(find.text('map'), findsOneWidget);
  });

  for (final fromPrompt in [false, true]) {
    testWidgets(
      'permission received in background waits to mint (prompt: $fromPrompt)',
      (tester) async {
        final granted = Completer<PermissionStatus>();
        final harness = _Harness(
          status: PermissionStatus.denied,
          pendingStatus: fromPrompt ? null : granted.future,
          pendingPermission: fromPrompt ? granted.future : null,
        );
        await harness.pump(tester);
        if (fromPrompt) {
          await harness.tapAr(tester);
          await tester.tap(find.text('Continue'));
        } else {
          await tester.tap(find.text('map'));
        }
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        granted.complete(PermissionStatus.granted);
        await tester.pump();
        expect(harness.mintRequests, isEmpty);
        expect(harness.fake.requests, isEmpty);

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        expect(harness.mintRequests, hasLength(1));
        expect(harness.fake.requests, hasLength(1));
      },
    );
  }

  for (final outcome in [
    'interrupted',
    'rollback',
    'inactive rollback',
    'brief inactive',
    'late reply',
    'cancelled',
  ]) {
    testWidgets('interrupted token is rechecked on resume ($outcome)', (
      tester,
    ) async {
      final mint = Completer<http.Response>();
      var tokenTime = DateTime.utc(2026);
      var elapsed = Duration.zero;
      final harness = _Harness(
        status: PermissionStatus.granted,
        mint: (_) => mint.future,
        tokenClock: () => tokenTime,
        tokenElapsed: () => elapsed,
      );
      await harness.pump(tester);
      await tester.tap(find.text('map'));
      await tester.pump();
      expect(harness.mintRequests, hasLength(1));

      final brief = outcome == 'brief inactive';
      final inactiveOnly = brief || outcome == 'inactive rollback';
      tester.binding.handleAppLifecycleStateChanged(
        inactiveOnly ? AppLifecycleState.inactive : AppLifecycleState.paused,
      );
      if (outcome != 'late reply') {
        mint.complete(http.Response(_mintedBody, 200));
      }
      await tester.pump();
      expect(harness.fake.requests, isEmpty);

      if (brief) {
        elapsed = const Duration(seconds: 1);
        await tester.pump(elapsed);
      } else if (outcome == 'rollback' || outcome == 'inactive rollback') {
        elapsed = const Duration(minutes: 31);
        tokenTime = tokenTime.add(elapsed);
        await tester.pump(const Duration(minutes: 31));
        tokenTime = tokenTime.subtract(const Duration(minutes: 32));
      } else if (outcome == 'cancelled') {
        expect(await tester.binding.handlePopRoute(), isTrue);
      }
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(harness.fake.requests, isEmpty);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      if (outcome == 'late reply') {
        mint.complete(http.Response(_mintedBody, 200));
      }
      await tester.pumpAndSettle();

      if (brief) {
        expect(harness.fake.requests, hasLength(1));
        expect(find.text('map'), findsOneWidget);
      } else {
        expect(harness.fake.requests, isEmpty);
        expect(
          find.text(outcome == 'cancelled' ? 'map' : 'Retry'),
          findsOneWidget,
        );
      }
      expect(harness.mintRequests, hasLength(1));
    });
  }

  testWidgets('Back during Unity ignores a late result', (tester) async {
    final launcher = _PendingLauncher();
    final harness = _Harness(
      status: PermissionStatus.granted,
      launcher: launcher,
    );
    await harness.pump(tester);
    await tester.tap(find.text('map'));
    await tester.pump();
    expect(launcher.requests, hasLength(1));

    await tester.pump(const Duration(milliseconds: 350));
    expect(await tester.binding.handlePopRoute(), isTrue);
    await tester.pump();
    expect(
      find.byType(IndoorArLaunchScreen, skipOffstage: false),
      findsOneWidget,
    );
    launcher.resultReady.complete(_error('ARCORE_UNSUPPORTED'));
    await tester.pumpAndSettle();
    expect(find.text("This phone doesn't support AR."), findsNothing);
    expect(find.text('map'), findsOneWidget);
  });

  testWidgets('a legacy localization failure returns without a floor prompt', (
    tester,
  ) async {
    final harness = _Harness(
      status: PermissionStatus.granted,
      result: const IndoorArResult(
        status: IndoorArStatus.localizationFailed,
        localizationQueries: 1,
        durationMs: 1,
      ),
    );
    await harness.pump(tester);
    await harness.tapAr(tester);

    expect(harness.fake.requests, hasLength(1));
    expect(find.text('map'), findsOneWidget);
    expect(
      find.textContaining('Could not match this camera view'),
      findsOneWidget,
    );
    expect(find.text('Try again'), findsNothing);
    expect(find.textContaining('Which floor'), findsNothing);
  });

  Future<void> expectArrival(
    WidgetTester tester, {
    required IndoorArResult result,
    String floor = '1',
    required Matcher shown,
  }) async {
    final json = jsonDecode(_fixture) as Map<String, dynamic>;
    ((json['place'] as Map<String, dynamic>)['indoor']
            as Map<String, dynamic>)['floor'] =
        floor;
    (json['place'] as Map<String, dynamic>)['floorNumber'] = floor;
    final harness = _Harness(
      status: PermissionStatus.granted,
      result: result,
      fetch: (_) async => http.Response(jsonEncode(json), 200),
    );
    await harness.pump(tester);
    await harness.tapAr(tester);
    expect(harness.fake.requests, hasLength(1));
    expect(find.textContaining('119'), shown);
  }

  testWidgets('floor 3 destination launches', (tester) async {
    await expectArrival(
      tester,
      floor: '3',
      result: const IndoorArResult(
        status: IndoorArStatus.arrived,
        checkDistanceM: 0.5,
        localizationQueries: 1,
        durationMs: 1,
      ),
      shown: findsOneWidget,
    );
  });

  testWidgets('destination sign arrival shows no distance', (tester) async {
    await expectArrival(
      tester,
      result: const IndoorArResult(
        status: IndoorArStatus.arrived,
        signRoom: 'VEC 119',
        localizationQueries: 1,
        durationMs: 1,
      ),
      shown: findsOneWidget,
    );
    expect(find.text('Found the 119 sign. You have arrived.'), findsOneWidget);
    expect(find.textContaining('m away'), findsNothing);
  });

  testWidgets('destination sign beats a placeholder distance', (tester) async {
    await expectArrival(
      tester,
      result: const IndoorArResult(
        status: IndoorArStatus.arrived,
        checkDistanceM: 0,
        signRoom: 'VEC119',
        localizationQueries: 1,
        durationMs: 1,
      ),
      shown: findsOneWidget,
    );
    expect(find.textContaining('m away'), findsNothing);
  });

  testWidgets('another room sign keeps the measured distance', (tester) async {
    await expectArrival(
      tester,
      result: const IndoorArResult(
        status: IndoorArStatus.arrived,
        checkDistanceM: 0.5,
        signRoom: 'VEC120',
        localizationQueries: 1,
        durationMs: 1,
      ),
      shown: findsOneWidget,
    );
    expect(
      find.text('MultiSet localized this area. Room 119 is 0.5 m away.'),
      findsOneWidget,
    );
  });

  testWidgets('distance-less arrival for another room is unreadable', (
    tester,
  ) async {
    await expectArrival(
      tester,
      result: const IndoorArResult(
        status: IndoorArStatus.arrived,
        signRoom: 'VEC120',
        localizationQueries: 1,
        durationMs: 1,
      ),
      shown: findsNothing,
    );
    expect(find.text('AR returned an unreadable result.'), findsOneWidget);
  });

  testWidgets('fetch failure offers retry without launching', (tester) async {
    var attempts = 0;
    final harness = _Harness(
      status: PermissionStatus.granted,
      fetch: (_) async {
        if (++attempts > 1) return http.Response(_fixture, 200);
        throw const SocketException('offline');
      },
    );
    await harness.pump(tester);
    await harness.tapAr(tester);
    expect(
      find.text(
        'Could not load this place. Check your connection and try again.',
      ),
      findsOneWidget,
    );
    expect(harness.fake.requests, isEmpty);
    expect(harness.statusChecks, 0);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(harness.fetchedIds, [_destinationId, _destinationId]);
    expect(harness.fake.requests.single.toJson(), vec119Request().toJson());
    expect(find.text('map'), findsOneWidget);
  });

  for (final (name, response, message)
      in <(String, Future<http.Response> Function(http.Request), String)>[
        (
          'authentication failure',
          (_) async => http.Response('', 401),
          'Could not verify your account. Sign in again and retry.',
        ),
        (
          'place API failure',
          (_) async => http.Response('', 503),
          'Could not load place details. Try again.',
        ),
      ]) {
    testWidgets('$name does not ask for camera or mint an AR token', (
      tester,
    ) async {
      final harness = _Harness(
        status: PermissionStatus.granted,
        fetch: response,
      );
      await harness.pump(tester);
      await harness.tapAr(tester);

      expect(find.text(message), findsOneWidget);
      expect(harness.statusChecks, 0);
      expect(harness.cameraRequests, 0);
      expect(harness.mintRequests, isEmpty);
      expect(harness.fake.requests, isEmpty);
    });
  }

  for (final failure in ['missing indoor', 'malformed indoor']) {
    testWidgets('$failure scans without a door pose', (tester) async {
      final harness = _Harness(
        status: PermissionStatus.denied,
        fetch: (_) async {
          final json = jsonDecode(_fixture) as Map<String, dynamic>;
          final place = json['place'] as Map<String, dynamic>;
          place['indoor'] = failure == 'missing indoor'
              ? null
              : {'doorKey': 'broken'};
          return http.Response(jsonEncode(json), 200);
        },
      );
      await harness.pump(tester);
      await harness.tapAr(tester);
      expect(find.text(_scanRationale), findsOneWidget);
      expect(harness.fake.requests, isEmpty);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(harness.fake.requests.single.toJson(), {
        'schemaVersion': 2,
        'mode': 'localize',
        'room': '119',
        'floor': '1',
        'mapCode': 'MSET_XTBY7AM7ZK77',
        'frame': 'multiset-mapset',
        'arToken': {
          'token': 'test-token',
          'expiresOn': '2026-01-01T00:30:00.000Z',
        },
      });
      expect(
        harness.fake.requests.single.toJson().containsKey('position'),
        isFalse,
      );
    });
  }

  testWidgets('localization-only success does not claim room distance', (
    tester,
  ) async {
    final harness = _Harness(
      status: PermissionStatus.granted,
      result: const IndoorArResult(
        status: IndoorArStatus.arrived,
        checkDistanceM: 0.5,
        localizationQueries: 1,
        durationMs: 1,
      ),
      fetch: (_) async {
        final json = jsonDecode(_fixture) as Map<String, dynamic>;
        (json['place'] as Map<String, dynamic>)['indoor'] = null;
        return http.Response(jsonEncode(json), 200);
      },
    );
    await harness.pump(tester);
    await harness.tapAr(tester);
    expect(find.textContaining('localized this area.'), findsOneWidget);
    expect(find.textContaining('m away'), findsNothing);
  });

  testWidgets('missing destination cannot launch VEC localization', (
    tester,
  ) async {
    final harness = _Harness(
      destinationId: null,
      status: PermissionStatus.granted,
    );
    await harness.pump(tester);
    await harness.tapAr(tester);
    expect(harness.fetchedIds, isEmpty);
    expect(harness.fake.requests, isEmpty);
    expect(harness.mintRequests, isEmpty);
  });

  testWidgets('unsupported building cannot launch VEC localization', (
    tester,
  ) async {
    final harness = _Harness(
      status: PermissionStatus.granted,
      fetch: (_) async {
        final json = jsonDecode(_fixture) as Map<String, dynamic>;
        (json['place'] as Map<String, dynamic>)['buildingCode'] = 'HC';
        (json['place'] as Map<String, dynamic>)['indoor'] = null;
        return http.Response(jsonEncode(json), 200);
      },
    );
    await harness.pump(tester);
    await harness.tapAr(tester);
    expect(harness.fake.requests, isEmpty);
    expect(harness.mintRequests, isEmpty);
  });

  testWidgets('a granted camera launches straight away', (tester) async {
    final harness = _Harness(status: PermissionStatus.granted);
    await harness.pump(tester);
    await harness.tapAr(tester);

    expect(harness.cameraRequests, 0);
    expect(harness.fake.requests.single.toJson(), vec119Request().toJson());
    expect(find.text('map'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('mints one token over authenticated POST and hands it to Unity', (
    tester,
  ) async {
    final harness = _Harness(status: PermissionStatus.granted);
    await harness.pump(tester);
    await harness.tapAr(tester);

    final mint = harness.mintRequests.single;
    expect(mint.method, 'POST');
    expect(mint.url.toString(), 'https://example.test/indoor/ar-token');
    expect(mint.headers['Authorization'], 'Bearer session-1');
    expect(harness.fake.requests.single.arToken?.token, 'test-token');
  });

  testWidgets('a refused camera never spends a token request', (tester) async {
    final harness = _Harness(camera: PermissionStatus.denied);
    await harness.pump(tester);
    await harness.tapArAndContinue(tester);

    expect(harness.mintRequests, isEmpty);
  });

  testWidgets('one 401 refreshes the session and retries once', (tester) async {
    var calls = 0;
    final harness = _Harness(
      status: PermissionStatus.granted,
      mint: (_) async => ++calls == 1
          ? http.Response('', 401)
          : http.Response(_mintedBody, 200),
    );
    await harness.pump(tester);
    await harness.tapAr(tester);

    expect(harness.session.refreshes, 1);
    expect(
      harness.mintRequests.last.headers['Authorization'],
      'Bearer session-2',
    );
    expect(harness.fake.requests, hasLength(1));
  });

  // The 401 case fails twice per fetch: the original call and its one refresh.
  for (final (name, failures, mint)
      in <(String, int, Future<http.Response> Function(http.Request))>[
        ('401', 2, (_) async => http.Response('', 401)),
        ('429', 1, (_) async => http.Response('', 429)),
        (
          '503',
          1,
          (_) async =>
              http.Response('{"error":{"code":"INDOOR_AR_UNAVAILABLE"}}', 503),
        ),
        (
          'network failure',
          1,
          (_) async => throw const SocketException('offline'),
        ),
        ('malformed body', 1, (_) async => http.Response('{"token":""}', 200)),
        (
          'expired token',
          1,
          (_) async => http.Response(
            jsonEncode({
              'token': 'test-token',
              'expiresOn': '2025-12-31T23:59:00.000Z',
            }),
            200,
          ),
        ),
        (
          'token about to expire',
          1,
          (_) async => http.Response(
            jsonEncode({
              'token': 'test-token',
              'expiresOn': '2026-01-01T00:00:30.000Z',
            }),
            200,
          ),
        ),
      ]) {
    testWidgets('token $name shows a retryable state and never launches', (
      tester,
    ) async {
      var attempts = 0;
      final harness = _Harness(
        status: PermissionStatus.granted,
        mint: (request) async => ++attempts > failures
            ? http.Response(_mintedBody, 200)
            : mint(request),
      );
      await harness.pump(tester);
      await harness.tapAr(tester);

      expect(
        find.text("Couldn't start AR. Check your connection and try again."),
        findsOneWidget,
      );
      expect(harness.fake.requests, isEmpty);
      expect(find.text('map'), findsNothing);

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(harness.fake.requests.single.arToken?.token, 'test-token');
      expect(find.text('map'), findsOneWidget);
    });
  }

  testWidgets('the rationale shows before the system prompt', (tester) async {
    final harness = _Harness();
    await harness.pump(tester);
    await harness.tapAr(tester);

    expect(find.text(_rationale), findsOneWidget);
    expect(harness.cameraRequests, 0);
    expect(harness.fake.requests, isEmpty);
  });

  testWidgets('declining the rationale returns to the map without asking', (
    tester,
  ) async {
    final harness = _Harness();
    await harness.pump(tester);
    await harness.tapAr(tester);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();

    expect(harness.cameraRequests, 0);
    expect(harness.fake.requests, isEmpty);
    expect(find.text('map'), findsOneWidget);
    expect(
      find.text('AR needs camera access. Tap the AR button to try again.'),
      findsOneWidget,
    );
  });

  testWidgets('allowing the camera launches once and returns to the map', (
    tester,
  ) async {
    final harness = _Harness();
    await harness.pump(tester);
    await harness.tapArAndContinue(tester);

    expect(harness.cameraRequests, 1);
    expect(harness.fake.requests.single.toJson(), vec119Request().toJson());
    expect(find.text('map'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('denied camera shows a message and returns to the map', (
    tester,
  ) async {
    final harness = _Harness(camera: PermissionStatus.denied);
    await harness.pump(tester);
    await harness.tapArAndContinue(tester);

    expect(harness.fake.requests, isEmpty);
    expect(find.text(_cameraOff), findsOneWidget);
    expect(find.text('map'), findsOneWidget);
  });

  testWidgets('every AR tap asks for the camera again', (tester) async {
    final harness = _Harness(camera: PermissionStatus.denied);
    await harness.pump(tester);
    await harness.tapArAndContinue(tester);
    expect(harness.cameraRequests, 1);

    harness.camera = PermissionStatus.granted;
    await harness.tapArAndContinue(tester);

    expect(harness.cameraRequests, 2);
    expect(harness.fake.requests, hasLength(1));
  });

  testWidgets('a camera turned on in settings needs no second prompt', (
    tester,
  ) async {
    final harness = _Harness(camera: PermissionStatus.permanentlyDenied);
    await harness.pump(tester);
    await harness.tapArAndContinue(tester);
    await tester.tap(find.text('Open settings'));
    await tester.pumpAndSettle();

    harness.status = PermissionStatus.granted;
    await harness.tapAr(tester);

    expect(harness.cameraRequests, 1);
    expect(harness.fake.requests, hasLength(1));
  });

  group('permanently denied camera', () {
    Future<_Harness> blocked(WidgetTester tester) async {
      final harness = _Harness(camera: PermissionStatus.permanentlyDenied);
      await harness.pump(tester);
      await harness.tapArAndContinue(tester);
      return harness;
    }

    testWidgets('offers settings and does not launch', (tester) async {
      final harness = await blocked(tester);

      expect(find.text(_cameraOff), findsOneWidget);
      expect(find.text('Open settings'), findsOneWidget);
      expect(harness.fake.requests, isEmpty);
    });

    testWidgets('opening settings returns to the map', (tester) async {
      final harness = await blocked(tester);
      await tester.tap(find.text('Open settings'));
      await tester.pumpAndSettle();

      expect(harness.settingsOpened, 1);
      expect(find.text('map'), findsOneWidget);
    });

    testWidgets('can go back to the map without settings', (tester) async {
      final harness = await blocked(tester);
      await tester.tap(find.text('Back to map'));
      await tester.pumpAndSettle();

      expect(harness.settingsOpened, 0);
      expect(find.text('map'), findsOneWidget);
    });
  });

  testWidgets('a build without Unity says so and returns to the map', (
    tester,
  ) async {
    final harness = _Harness(
      status: PermissionStatus.granted,
      result: const IndoorArResult.unavailable(),
    );
    await harness.pump(tester);
    await harness.tapAr(tester);

    expect(find.text('AR is not included in this build.'), findsOneWidget);
    expect(find.text('map'), findsOneWidget);
  });

  for (final (code, text) in const [
    ('ARCORE_UNSUPPORTED', "This phone doesn't support AR."),
    ('UNITY_EXITED', 'AR closed unexpectedly.'),
    ('BAD_REQUEST', "AR couldn't start."),
    ('BAD_RESULT', 'AR returned an unreadable result.'),
    ('SOMETHING_NEW', 'AR failed (SOMETHING_NEW).'),
  ]) {
    testWidgets('error $code has its message and returns to the map', (
      tester,
    ) async {
      final harness = _Harness(
        status: PermissionStatus.granted,
        result: _error(code),
      );
      await harness.pump(tester);
      await harness.tapAr(tester);

      expect(find.text(text), findsOneWidget);
      expect(find.text('map'), findsOneWidget);
    });
  }

  testWidgets('a throwing launch returns to the map', (tester) async {
    final harness = _Harness(
      status: PermissionStatus.granted,
      launcher: _ThrowingLauncher(),
    );
    await harness.pump(tester);
    await harness.tapAr(tester);

    expect(find.text('AR closed unexpectedly.'), findsOneWidget);
    expect(find.text('map'), findsOneWidget);
  });

  testWidgets('a throwing launch after the prompt returns to the map', (
    tester,
  ) async {
    final harness = _Harness(launcher: _ThrowingLauncher());
    await harness.pump(tester);
    await harness.tapArAndContinue(tester);

    expect(find.text('AR closed unexpectedly.'), findsOneWidget);
    expect(find.text('map'), findsOneWidget);
  });

  testWidgets('on iOS it checks the camera and launches', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final harness = _Harness(status: PermissionStatus.granted);
    await harness.pump(tester);
    await harness.tapAr(tester);

    expect(harness.statusChecks, 1);
    expect(harness.fake.requests, hasLength(1));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('on other platforms it does not check the camera', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    final harness = _Harness();
    await harness.pump(tester);
    await harness.tapAr(tester);

    expect(harness.statusChecks, 0);
    expect(harness.cameraRequests, 0);
    expect(harness.fake.requests, isEmpty);
    expect(
      find.text("AR mode isn't available on this device."),
      findsOneWidget,
    );
    expect(find.text('map'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });
}
