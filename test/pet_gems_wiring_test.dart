import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:navipet/data/app_state.dart';
import 'package:navipet/data/pet_gems_gateway.dart';
import 'package:navipet/data/pet_item_catalog.dart';
import 'package:navipet/data/pet_outfit_cache.dart';
import 'package:navipet/data/user_account.dart';
import 'package:navipet/screens/pet_customization_screen.dart';
import 'package:navipet/screens/pet_home_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/flow_fakes.dart' as harness;

final _beforeReset = DateTime.utc(2026, 11, 1, 7, 59);
final _reset = DateTime.utc(2026, 11, 1, 8);

PetScreenData _screen({
  int? balance = 40,
  int? earned = 5,
  List<String>? equipped = const ['lb_cap'],
  DateTime? reset,
}) => PetScreenData(
  nextResetAt: reset ?? _reset,
  balance: balance,
  dailyLoginEarned: earned,
  equippedIds: equipped,
  catalog: const PetPackCatalog.bundled(),
);

SupabaseClient _client() {
  final client = SupabaseClient(
    'https://database.test',
    'public-key',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
    httpClient: MockClient((request) async {
      if (request.url.path == '/auth/v1/logout') {
        return http.Response('', 204);
      }
      expect(request.method, 'GET');
      return http.Response(
        '[]',
        200,
        headers: {'content-type': 'application/json'},
        request: request,
      );
    }),
  );
  addTearDown(client.dispose);
  return client;
}

Future<void> _session(SupabaseClient client, String userId) =>
    client.auth.setInitialSession(
      jsonEncode({
        'access_token': 'token-$userId',
        'token_type': 'bearer',
        'user': {
          'id': userId,
          'aud': 'authenticated',
          'email': '$userId@example.com',
          'app_metadata': {},
          'user_metadata': {},
          'created_at': '2026-01-01T00:00:00Z',
        },
      }),
    );

Future<void> _flushEvents() => pumpEventQueue();

Future<void> _dispose(AppState state) async {
  await _flushEvents();
  state.dispose();
}

/// Stands in for the backend's pet endpoints. [balance] is the server's truth.
class _Gateway implements PetGemsGateway {
  int balance = 40;
  Set<String> owned = {};
  String? equipped;
  Object? walletError;
  int gemsCalls = 0;
  final launchUsers = <String>[];
  Future<PetScreenData> Function(String)? launchOverride;
  Future<PetWallet> Function()? walletOverride;
  final buys = <String>[];

  @override
  Future<PetWallet> getGems() async {
    gemsCalls++;
    final override = walletOverride;
    if (override != null) return override();
    if (walletError != null) throw walletError!;
    return PetWallet(balance, equipped, {...owned});
  }

  @override
  Future<PetScreenData> openPetScreen(String userId) async {
    launchUsers.add(userId);
    final override = launchOverride;
    if (override != null) return override(userId);
    return _screen(balance: balance);
  }

  @override
  Future<PetWallet> buy(String outfitId, {bool equip = false}) async {
    buys.add(outfitId);
    const price = 20;
    if (balance < price) {
      throw PetGemsException(
        'Not enough gems',
        409,
        shortfall: price - balance,
      );
    }
    balance -= price;
    owned.add(outfitId);
    return PetWallet(balance, equipped, const {});
  }

  @override
  Future<PetWallet> equip(String outfitId) async =>
      PetWallet(balance, equipped = outfitId, const {});

  @override
  Future<String> startNavigation(String id, double lat, double lng) async =>
      'trip';

  @override
  Future<int> finishNavigation(String id, double lat, double lng) async => 0;
}

class _AppState extends AppState {
  _AppState(PetGemsGateway gateway)
    : super(petGemsGateway: gateway, now: () => _beforeReset);

  @override
  bool get isAuthenticated => true;

  @override
  UserAccount? get activeUser => const UserAccount(
    id: 'user',
    name: 'Alex',
    email: 'alex@example.com',
    avatarColor: Color(0xFF002B5B),
    gems: 0,
    level: 1,
  );
}

Future<void> _pump(WidgetTester tester, AppState state, String location) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: location,
    routes: [
      GoRoute(
        path: '/pet',
        builder: (context, state) => const PetHomeScreen(),
        routes: [
          GoRoute(
            path: 'shop',
            builder: (context, state) => const PetCustomizationScreen(),
          ),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  addTearDown(state.dispose);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: state),
        ChangeNotifierProvider.value(value: harness.build()),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('pet launch', () {
    test('constructor and duplicate auth events share one launch', () async {
      final client = _client();
      await _session(client, 'first');
      final reply = Completer<PetScreenData>();
      final gateway = _Gateway()..launchOverride = (_) => reply.future;
      final state = AppState(
        supabase: client,
        petGemsGateway: gateway,
        now: () => _beforeReset,
      );
      addTearDown(() => _dispose(state));

      await _session(client, 'first');
      await _flushEvents();
      expect(gateway.launchUsers, ['first']);
      reply.complete(_screen());
      await state.loadPetScreen();
      await _session(client, 'first');
      await _flushEvents();

      expect(gateway.launchUsers, ['first']);
      expect(gateway.gemsCalls, 0);
      expect(state.points, 40);
      expect(PetOutfitCache.latest('first')!.single.id, 'lb_cap');
    });

    test('same-day reopen makes no call and restores persisted data', () async {
      final client = _client();
      await _session(client, 'reopen');
      final gateway = _Gateway();
      final first = AppState(
        supabase: client,
        petGemsGateway: gateway,
        now: () => _beforeReset,
      );
      await first.loadPetScreen();
      gateway.balance = 53;
      await first.refreshPoints();
      await first.applyPackBalance('reopen', 51);
      await _dispose(first);

      // Recreate the local account data from disk, including the outfit.
      final prefs = await SharedPreferences.getInstance();
      final wallet = prefs.getString('pet_screen_wallet.reopen')!;
      final outfit = prefs.getString('pet_outfit.reopen')!;
      expect(jsonDecode(wallet)['balance'], 51);
      await PetOutfitCache.clear('reopen');
      await prefs.setString('pet_outfit.reopen', outfit);
      final reopened = AppState(
        supabase: client,
        petGemsGateway: gateway,
        now: () => _beforeReset,
      );
      addTearDown(() => _dispose(reopened));
      await reopened.loadPetScreen();

      expect(gateway.launchUsers, ['reopen']);
      expect(gateway.gemsCalls, 1);
      expect(reopened.points, 51);
      expect(PetOutfitCache.latest('reopen')!.single.id, 'lb_cap');
    });

    for (final restart in [false, true]) {
      final trigger = restart ? 'relaunch' : 'resume';
      test('$trigger at the reset boundary requests new data once', () async {
        final client = _client();
        await _session(client, trigger);
        var now = _beforeReset;
        final gateway = _Gateway()
          ..launchOverride = (_) async => _screen(
            balance: now == _reset ? 45 : 40,
            reset: now == _reset ? _reset.add(const Duration(hours: 25)) : null,
          );
        var state = AppState(
          supabase: client,
          petGemsGateway: gateway,
          now: () => now,
        );
        addTearDown(() => _dispose(state));
        await state.loadPetScreen();
        now = _reset;
        if (restart) {
          await _dispose(state);
          state = AppState(
            supabase: client,
            petGemsGateway: gateway,
            now: () => now,
          );
        }
        await Future.wait([state.loadPetScreen(), state.loadPetScreen()]);
        await state.loadPetScreen();

        expect(gateway.launchUsers, [trigger, trigger]);
        expect(gateway.gemsCalls, 0);
        expect(state.points, 45);
      });
    }

    test('partial data displays and waits for a tap to retry', () async {
      final client = _client();
      await _session(client, 'partial');
      final gateway = _Gateway()
        ..launchOverride = (_) async => _screen(balance: null);
      final state = AppState(
        supabase: client,
        petGemsGateway: gateway,
        now: () => _beforeReset,
      );
      addTearDown(() => _dispose(state));
      await state.loadPetScreen();
      await _session(client, 'partial');
      await _flushEvents();

      expect(gateway.launchUsers, ['partial']);
      expect(state.petLoaded, isFalse);
      expect(state.petError, isNotNull);
      expect(PetOutfitCache.latest('partial')!.single.id, 'lb_cap');

      gateway.launchOverride = null;
      await state.refreshPetScreenOnTap();
      expect(gateway.launchUsers, ['partial', 'partial']);
      expect(gateway.gemsCalls, 0);
      expect(state.points, 40);
      expect(state.petError, isNull);
    });

    test('failed daily claim does not suppress another launch', () async {
      final client = _client();
      await _session(client, 'claim-failed');
      final gateway = _Gateway()
        ..launchOverride = (_) async => _screen(earned: null);
      final first = AppState(
        supabase: client,
        petGemsGateway: gateway,
        now: () => _beforeReset,
      );
      await first.loadPetScreen();
      expect(first.points, 40);
      expect(first.petLoaded, isTrue);
      await _dispose(first);

      gateway.launchOverride = null;
      final reopened = AppState(
        supabase: client,
        petGemsGateway: gateway,
        now: () => _beforeReset,
      );
      addTearDown(() => _dispose(reopened));
      await reopened.loadPetScreen();
      expect(gateway.launchUsers, ['claim-failed', 'claim-failed']);
    });

    test('offline after reset keeps the saved balance and outfit', () async {
      final client = _client();
      await _session(client, 'offline');
      final gateway = _Gateway();
      final first = AppState(
        supabase: client,
        petGemsGateway: gateway,
        now: () => _beforeReset,
      );
      await first.loadPetScreen();
      await _dispose(first);
      gateway.launchOverride = (_) async =>
          throw const PetGemsException('Offline', 0);
      final reopened = AppState(
        supabase: client,
        petGemsGateway: gateway,
        now: () => _reset,
      );
      addTearDown(() => _dispose(reopened));
      await reopened.loadPetScreen();
      await _flushEvents();
      expect(reopened.points, 40);
      expect(reopened.petLoaded, isTrue);
      expect(PetOutfitCache.latest('offline')!.single.id, 'lb_cap');
      expect(reopened.petError, 'Offline');
      expect(gateway.launchUsers, ['offline', 'offline']);
      expect(gateway.gemsCalls, 0);
    });

    test(
      'sign-out clears both copies and signed-out resume makes no call',
      () async {
        final client = _client();
        await _session(client, 'signout');
        final gateway = _Gateway();
        final state = AppState(
          supabase: client,
          petGemsGateway: gateway,
          now: () => _beforeReset,
        );
        addTearDown(() => _dispose(state));
        await state.loadPetScreen();
        await state.signOut();
        await state.loadPetScreen();

        final prefs = await SharedPreferences.getInstance();
        expect(prefs.containsKey('pet_screen_wallet.signout'), isFalse);
        expect(prefs.containsKey('pet_outfit.signout'), isFalse);
        expect(PetOutfitCache.latest('signout'), isNull);
        expect(state.points, 0);
        expect(state.petLoaded, isFalse);
        expect(gateway.launchUsers, ['signout']);
      },
    );

    test(
      'account switch ignores a late response from the old account',
      () async {
        final client = _client();
        final reply = Completer<PetScreenData>();
        final gateway = _Gateway()
          ..launchOverride = (user) async => user == 'old'
              ? reply.future
              : _screen(balance: 52, equipped: ['cowboy_hat']);
        final state = AppState(
          supabase: client,
          petGemsGateway: gateway,
          now: () => _beforeReset,
        );
        addTearDown(() => _dispose(state));
        await state.loadPetScreen();
        expect(gateway.launchUsers, isEmpty);
        await _session(client, 'old');
        await _flushEvents();
        final oldLoad = state.loadPetScreen();
        expect(gateway.launchUsers, ['old']);

        await _session(client, 'new');
        await _flushEvents();
        await state.loadPetScreen();
        reply.complete(_screen(balance: 97));
        await oldLoad;

        expect(gateway.launchUsers, ['old', 'new']);
        expect(state.points, 52);
        expect(PetOutfitCache.latest('new')!.single.id, 'cowboy_hat');
        expect(PetOutfitCache.latest('old'), isNull);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.containsKey('pet_screen_wallet.old'), isFalse);
      },
    );
  });

  group('wallet state', () {
    test('a stale pack read cannot undo a newer balance', () async {
      final state = _AppState(_Gateway());
      final revision = state.petBalanceRevision;
      await state.refreshPoints();

      await state.applyPackBalance('user', 100, readRevision: revision);
      expect(state.points, 40);

      await state.applyPackBalance('user', 90);
      expect(state.points, 90);
    });

    test(
      'a failed load is reported and not shown as a loaded wallet',
      () async {
        final gateway = _Gateway()
          ..walletError = const PetGemsException(
            'Sign in to use pet gems.',
            401,
          );
        final state = _AppState(gateway);

        await state.refreshPoints();

        expect(state.petLoaded, isFalse);
        expect(state.petBusy, isFalse);
        expect(state.petError, 'Sign in to use pet gems.');
      },
    );

    test('an older response never overwrites a newer one', () async {
      final older = Completer<PetWallet>();
      final newer = Completer<PetWallet>();
      final gateway = _Gateway();
      final state = _AppState(gateway);

      gateway.walletOverride = () => older.future;
      final first = state.refreshPoints();
      gateway.walletOverride = () => newer.future;
      final second = state.refreshPoints();

      newer.complete(const PetWallet(50, null, {}));
      await second;
      older.complete(const PetWallet(10, null, {}));
      await first;

      expect(state.points, 50);
      expect(state.petBusy, isFalse);
    });

    test('buying takes the new balance from the server', () async {
      final gateway = _Gateway();
      final state = _AppState(gateway);
      await state.refreshPoints();

      await state.buyOutfit('csulb_tee');

      expect(gateway.buys, ['csulb_tee']);
      expect(state.points, 20);
      expect(state.ownedOutfits, {'csulb_tee'});
    });

    test(
      'insufficient gems reports the shortfall and reloads the balance',
      () async {
        final gateway = _Gateway();
        final state = _AppState(gateway);
        await state.refreshPoints();
        expect(state.points, 40);
        gateway.balance = 12; // spent on another device since the last load

        await expectLater(
          state.buyOutfit('csulb_tee'),
          throwsA(
            isA<PetGemsException>()
                .having((error) => error.statusCode, 'status', 409)
                .having((error) => error.shortfall, 'shortfall', 8),
          ),
        );
        await Future<void>.delayed(Duration.zero);

        expect(state.points, 12);
        expect(state.ownedOutfits, isEmpty);
      },
    );
  });

  group('screens', () {
    testWidgets('Pet Home shows a spinner, then the server balance', (
      tester,
    ) async {
      final gateway = _Gateway();
      final state = _AppState(gateway);
      await _pump(tester, state, '/pet');
      expect(find.text('40'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      await state.loadPetScreen();
      await tester.pump();

      expect(find.text('40'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      gateway.balance = 55;
      await tester.tap(find.text('40'));
      await tester.pump();
      expect(find.text('55'), findsOneWidget);
      expect(gateway.launchUsers, ['user']);
      expect(gateway.gemsCalls, 1);
    });
  });
}
