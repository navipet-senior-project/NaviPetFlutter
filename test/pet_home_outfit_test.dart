import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:navipet/data/auth_token_provider.dart';
import 'package:navipet/data/pet_item_catalog.dart';
import 'package:navipet/data/pet_outfit_cache.dart';
import 'package:navipet/data/pet_pack_service.dart';
import 'package:navipet/widgets/pet_outfit_layers.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Token implements AuthTokenProvider {
  @override
  Future<String?> token({bool forceRefresh = false}) async => 'test-token';
}

/// A wardrobe that wears the LB cap and counts reads.
(HttpPetPackService, List<String>) _wardrobe(
  String userId, {
  Future<http.Response>? read,
}) {
  final calls = <String>[];
  final client = MockClient((request) async {
    calls.add('${request.method} ${request.url.path}');
    return switch (request.url.path) {
      '/pet/wardrobe' when request.method == 'GET' =>
        read ??
            http.Response(
              '{"equipped":[{"category":"hats","outfit_id":"lb_cap"}]}',
              200,
            ),
      '/pet/packs/catalog' => http.Response('Not found', 404),
      _ => http.Response('', 204),
    };
  });
  return (
    HttpPetPackService(
      baseUrl: 'https://backend.example',
      supabaseUrl: 'https://database.example',
      supabasePublishableKey: 'test-key',
      auth: _Token(),
      client: client,
      userId: userId,
    ),
    calls,
  );
}

Widget _home(HttpPetPackService service) => MaterialApp(
  home: Center(
    child: SizedBox.square(
      dimension: 150,
      child: PetHomeOutfit(key: ValueKey(service.userId), service: service),
    ),
  ),
);

List<ImageProvider> _art(WidgetTester tester) => [
  for (final image in tester.widgetList<Image>(find.byType(Image))) image.image,
];

const _lbCap = AssetImage('assets/images/pet_items/navipet-5.png');

void main() {
  test(
    'A save with a lost reply makes the next visit ask the server',
    () async {
      SharedPreferences.setMockInitialValues({});
      final service = HttpPetPackService(
        baseUrl: 'https://backend.example',
        supabaseUrl: 'https://database.example',
        supabasePublishableKey: 'test-key',
        auth: _Token(),
        userId: 'lost-reply',
        client: MockClient((request) async {
          if (request.method == 'PUT') throw http.ClientException('dropped');
          return http.Response(
            '{"equipped":[{"category":"hats","outfit_id":"lb_cap"}]}',
            200,
          );
        }),
      );
      await service.loadOutfit();
      expect(PetOutfitCache.confirmed('lost-reply'), isNotNull);
      await expectLater(
        service.equip(
          const PetPackCatalog.bundled().findItem('cowboy_hat')!,
          wearing: true,
        ),
        throwsA(isA<http.ClientException>()),
      );
      expect(PetOutfitCache.confirmed('lost-reply'), isNull);
      expect(PetOutfitCache.latest('lost-reply')!.single.id, 'lb_cap');
    },
  );

  testWidgets('Missing server art draws nothing on the pet', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Stack(
          children: petOutfitLayers(const [
            PetItem('gone', 'Gone', PetItemCategory.hats, null),
          ]).toList(),
        ),
      ),
    );
    expect(find.byType(Icon), findsNothing);
  });

  test('A save before the first load updates the stored outfit', () async {
    SharedPreferences.setMockInitialValues({
      'pet_outfit.save-first':
          '[{"id":"lb_cap","name":"LB Cap","category":"hats"},'
          '{"id":"csulb_tee","name":"CSULB Tee","category":"clothes"}]',
    });
    final (service, calls) = _wardrobe('save-first');
    await service.equip(
      const PetPackCatalog.bundled().findItem('lb_cap')!,
      wearing: false,
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('pet_outfit.save-first'), isNot(contains('lb_cap')));
    expect(prefs.getString('pet_outfit.save-first'), contains('csulb_tee'));
    expect(calls, ['DELETE /pet/wardrobe/hats/lb_cap']);
  });

  test(
    'Overlapping saves are sent in order even when the first fails',
    () async {
      SharedPreferences.setMockInitialValues({});
      final started = Completer<void>();
      final first = Completer<http.Response>();
      var sends = 0;
      final service = HttpPetPackService(
        baseUrl: 'https://backend.example',
        supabaseUrl: 'https://database.example',
        supabasePublishableKey: 'test-key',
        auth: _Token(),
        client: MockClient((request) async {
          if (++sends == 1) {
            started.complete();
            return first.future;
          }
          return http.Response('', 204);
        }),
        userId: 'serialized',
      );
      final cap = const PetPackCatalog.bundled().findItem('lb_cap')!;
      final failed = expectLater(
        service.equip(cap, wearing: true),
        throwsA(isA<PackProblem>()),
      );
      await started.future;
      final removal = service.equip(cap, wearing: false);
      await Future<void>.delayed(Duration.zero);
      final sendsWhilePending = sends;
      first.complete(http.Response('{}', 500));
      await failed;
      await removal;
      expect(sendsWhilePending, 1);
      expect(sends, 2);
    },
  );

  test('A read finishing after a save returns the saved outfit', () async {
    SharedPreferences.setMockInitialValues({});
    final reading = Completer<void>();
    final staleRead = Completer<http.Response>();
    var reads = 0;
    final service = HttpPetPackService(
      baseUrl: 'https://backend.example',
      supabaseUrl: 'https://database.example',
      supabasePublishableKey: 'test-key',
      auth: _Token(),
      client: MockClient((request) async {
        if (request.url.path.endsWith('/catalog')) {
          return http.Response('{}', 404);
        }
        if (request.method != 'GET') return http.Response('', 204);
        if (++reads == 1) return http.Response('{"equipped":[]}', 200);
        reading.complete();
        return staleRead.future;
      }),
      userId: 'read-during-save',
    );
    await service.loadOutfit();
    final outfit = service.loadOutfit();
    await reading.future;

    final cap = const PetPackCatalog.bundled().findItem('lb_cap')!;
    await service.equip(cap, wearing: true);
    staleRead.complete(http.Response('{"equipped":[]}', 200));

    expect((await outfit).map((item) => item.id), ['lb_cap']);
    expect(reads, 2);
  });

  for (final collection in [false, true]) {
    final kind = collection ? 'Collection' : 'Outfit';
    test('$kind reads wait for a save that is still in flight', () async {
      SharedPreferences.setMockInitialValues({});
      final reading = Completer<void>();
      final staleRead = Completer<http.Response>();
      final saving = Completer<void>();
      final saveResponse = Completer<http.Response>();
      var reads = 0;
      final service = HttpPetPackService(
        baseUrl: 'https://backend.example',
        supabaseUrl: 'https://database.example',
        supabasePublishableKey: 'test-key',
        auth: _Token(),
        client: MockClient((request) async {
          if (request.url.path.endsWith('/catalog')) {
            return http.Response('{}', 404);
          }
          if (request.method == 'PUT') {
            saving.complete();
            return saveResponse.future;
          }
          ++reads;
          reading.complete();
          return staleRead.future;
        }),
        userId: 'read-while-saving-$kind',
      );
      final (initial, _) = _wardrobe(service.userId!);
      await initial.loadOutfit();
      final outfit = collection
          ? service.load().then((state) => state.equipped.values)
          : service.loadOutfit().then((items) => items.map((item) => item.id));
      await reading.future;

      final cap = const PetPackCatalog.bundled().findItem('lb_cap')!;
      final save = service.equip(cap, wearing: true);
      await saving.future;
      staleRead.complete(
        http.Response(
          '{"balance":0,"unopened":0,"owned":[],"equipped":[]}',
          200,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      saveResponse.complete(http.Response('', 204));
      await save;

      expect(await outfit, ['lb_cap']);
      expect(reads, 1);
    });
  }

  testWidgets('An account change replaces the outfit on the mounted Home', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final (service, _) = _wardrobe('switch-from');
    final (other, _) = _wardrobe('switch-to');
    await tester.pumpWidget(_home(service));
    await tester.pumpAndSettle();
    expect(_art(tester), [_lbCap]);
    final never = Completer<Iterable<PetItem>>();
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox.square(
            dimension: 150,
            child: PetHomeOutfit(
              key: ValueKey(other.userId),
              service: other,
              loadOutfit: () => never.future,
            ),
          ),
        ),
      ),
    );
    expect(_art(tester), isEmpty);
  });

  testWidgets('An incomplete catalog cannot keep an old outfit confirmed', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    var hat = 'lb_cap';
    var wardrobeReads = 0;
    final service = HttpPetPackService(
      baseUrl: 'https://backend.example',
      supabaseUrl: 'https://database.example',
      supabasePublishableKey: 'test-key',
      auth: _Token(),
      client: MockClient((request) async {
        if (request.url.path.endsWith('/catalog')) {
          return http.Response('{}', 404);
        }
        if (request.url.path == '/pet/wardrobe') wardrobeReads++;
        return http.Response(
          jsonEncode({
            'balance': 0,
            'unopened': 0,
            'owned': [hat],
            'equipped': [
              {'category': 'hats', 'outfit_id': hat},
            ],
          }),
          200,
        );
      }),
      userId: 'partial-catalog',
    );
    await tester.pumpWidget(_home(service));
    await tester.pumpAndSettle();
    expect(_art(tester), [_lbCap]);

    await tester.pumpWidget(const SizedBox.shrink());
    hat = 'unbundled_hat';
    await service.load();
    await tester.pumpWidget(_home(service));
    await tester.pumpAndSettle();
    expect(wardrobeReads, 2);
    expect(_art(tester), isEmpty);
  });

  testWidgets('Reopening Pet Home draws the outfit at once, without a read', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final (service, calls) = _wardrobe('reopen');
    await tester.pumpWidget(_home(service));
    await tester.pumpAndSettle();
    expect(_art(tester), [_lbCap]);

    await tester.pumpWidget(const SizedBox.shrink());
    calls.clear();
    await tester.pumpWidget(_home(service));
    expect(_art(tester), [_lbCap]);
    expect(calls, isEmpty);

    // A save updates the drawn outfit without reading it back.
    await service.equip(
      const PetPackCatalog.bundled().findItem('lb_cap')!,
      wearing: false,
    );
    await tester.pumpAndSettle();
    expect(_art(tester), isEmpty);
    expect(calls, ['DELETE /pet/wardrobe/hats/lb_cap']);
  });

  testWidgets('A collection load updates the already mounted Pet Home', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final (home, calls) = _wardrobe('mounted-refresh');
    final collection = HttpPetPackService(
      baseUrl: 'https://backend.example',
      supabaseUrl: 'https://database.example',
      supabasePublishableKey: 'test-key',
      auth: _Token(),
      client: MockClient(
        (request) async => request.url.path.endsWith('/catalog')
            ? http.Response('{}', 404)
            : http.Response(
                '{"balance":0,"unopened":0,"owned":[],"equipped":[]}',
                200,
              ),
      ),
      userId: home.userId,
    );
    await tester.pumpWidget(_home(home));
    await tester.pumpAndSettle();
    expect(_art(tester), [_lbCap]);

    await collection.load();
    await tester.pump();
    expect(_art(tester), isEmpty);
    expect(calls, ['GET /pet/wardrobe']);
  });

  testWidgets('A stored outfit shows before the server answers, per account', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'pet_outfit.restart':
          '[{"id":"lb_cap","name":"LB Cap","category":"hats",'
          '"asset":"assets/images/pet_items/navipet-5.png"}]',
    });
    final never = Completer<Iterable<PetItem>>();
    final (service, _) = _wardrobe('restart');
    final (other, _) = _wardrobe('someone-else');
    await tester.pumpWidget(
      MaterialApp(
        home: PetHomeOutfit(service: service, loadOutfit: () => never.future),
      ),
    );
    await tester.pumpAndSettle();
    expect(_art(tester), [_lbCap]);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      MaterialApp(
        home: PetHomeOutfit(service: other, loadOutfit: () => never.future),
      ),
    );
    await tester.pumpAndSettle();
    expect(_art(tester), isEmpty);
  });

  testWidgets('A fast cold revalidation still shows the stored outfit first', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'pet_outfit.fast-revalidation':
          '[{"id":"lb_cap","name":"LB Cap","category":"hats",'
          '"asset":"assets/images/pet_items/navipet-5.png"}]',
    });
    final calls = <String>[];
    final service = HttpPetPackService(
      baseUrl: 'https://backend.example',
      supabaseUrl: 'https://database.example',
      supabasePublishableKey: 'test-key',
      auth: _Token(),
      client: MockClient((request) async {
        calls.add(request.url.path);
        return http.Response('{"equipped":[]}', 200);
      }),
      userId: 'fast-revalidation',
    );
    await tester.pumpWidget(_home(service));
    await tester.pump();
    expect(_art(tester), [_lbCap]);

    await tester.pumpAndSettle();
    expect(_art(tester), isEmpty);
    expect(calls, ['/pet/wardrobe']);
  });

  testWidgets('Reopening Pet Home shares its pending cold revalidation', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'pet_outfit.cold-reopen':
          '[{"id":"lb_cap","name":"LB Cap","category":"hats",'
          '"asset":"assets/images/pet_items/navipet-5.png"}]',
    });
    final response = Completer<http.Response>();
    final (first, firstCalls) = _wardrobe('cold-reopen', read: response.future);
    final (second, secondCalls) = _wardrobe(
      'cold-reopen',
      read: response.future,
    );
    await tester.pumpWidget(_home(first));
    await tester.pumpAndSettle();
    expect(firstCalls, ['GET /pet/wardrobe']);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(_home(second));
    expect(_art(tester), [_lbCap]);
    await tester.pumpAndSettle();
    response.complete(http.Response('{"equipped":[]}', 200));
    await tester.pumpAndSettle();
    expect(_art(tester), isEmpty);
    expect(secondCalls, isEmpty);
  });

  testWidgets('Pet Home loads and refreshes a signed-in wardrobe', (
    tester,
  ) async {
    final initial = Completer<Iterable<PetItem>>();
    final refreshed = Completer<Iterable<PetItem>>();
    var loads = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox.square(
            dimension: 150,
            child: PetHomeOutfit(
              loadOutfit: () =>
                  loads++ == 0 ? initial.future : refreshed.future,
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    const catalog = PetPackCatalog.bundled();
    initial.complete(catalog.equippedItems(['lb_cap']));
    await tester.pump();
    expect(find.byType(Image), findsOneWidget);

    HttpPetPackService.wardrobeChanges.value++;
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(loads, 2);
    refreshed.complete([
      catalog.findItem('grad_cap')!,
      catalog.findItem('csulb_tee')!,
      const PetItem(
        'new_glasses',
        'New Glasses',
        PetItemCategory.accessories,
        null,
        imageUrl: 'https://art.example/glasses.png',
      ),
    ]);
    await tester.pumpAndSettle();
    expect(
      tester.widgetList<Image>(find.byType(Image)).map((image) => image.image),
      [
        const AssetImage('assets/images/pet_items/navipet-3.png'),
        const AssetImage('assets/images/pet_items/navipet-4.png'),
        const NetworkImage('https://art.example/glasses.png'),
      ],
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
