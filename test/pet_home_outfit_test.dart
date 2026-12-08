import 'dart:async';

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

/// A collection that wears the LB cap and counts requests.
(HttpPetPackService, List<String>) _wardrobe(String userId) {
  final calls = <String>[];
  final client = MockClient((request) async {
    calls.add('${request.method} ${request.url.path}');
    return switch (request.url.path) {
      '/pet/packs' => _collectionWith('lb_cap'),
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

http.Response _collectionWith(String id) => http.Response(
  '{"balance":0,"unopened":0,"owned":[],'
  '"equipped":[{"category":"hats","outfit_id":"$id"}]}',
  200,
);

Widget _home(String userId) => MaterialApp(
  home: Center(
    child: SizedBox.square(
      dimension: 150,
      child: PetHomeOutfit(userId: userId),
    ),
  ),
);

List<ImageProvider> _art(WidgetTester tester) => [
  for (final image in tester.widgetList<Image>(find.byType(Image))) image.image,
];

const _lbCap = AssetImage('assets/images/pet_items/navipet-5.png');

void main() {
  test(
    'A save with a lost reply leaves the cached outfit unconfirmed',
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
          if (request.url.path.endsWith('/catalog')) {
            return http.Response('{}', 404);
          }
          return _collectionWith('lb_cap');
        }),
      );
      await service.load();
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
        if (++reads == 1) {
          return http.Response(
            '{"balance":0,"unopened":0,"owned":[],"equipped":[]}',
            200,
          );
        }
        reading.complete();
        return staleRead.future;
      }),
      userId: 'read-during-save',
    );
    await service.load();
    final outfit = service.load();
    await reading.future;

    final cap = const PetPackCatalog.bundled().findItem('lb_cap')!;
    await service.equip(cap, wearing: true);
    staleRead.complete(
      http.Response('{"balance":0,"unopened":0,"owned":[],"equipped":[]}', 200),
    );

    expect((await outfit).equipped.values, ['lb_cap']);
    expect(reads, 2);
  });

  test('Collection reads wait for a save that is still in flight', () async {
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
      userId: 'read-while-saving',
    );
    final (initial, _) = _wardrobe(service.userId!);
    await initial.load();
    final outfit = service.load().then((state) => state.equipped.values);
    await reading.future;

    final cap = const PetPackCatalog.bundled().findItem('lb_cap')!;
    final save = service.equip(cap, wearing: true);
    await saving.future;
    staleRead.complete(
      http.Response('{"balance":0,"unopened":0,"owned":[],"equipped":[]}', 200),
    );
    await Future<void>.delayed(Duration.zero);
    saveResponse.complete(http.Response('', 204));
    await save;

    expect(await outfit, ['lb_cap']);
    expect(reads, 1);
  });
  testWidgets('Pet Home renders the cached outfit and tracks saves', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final (service, calls) = _wardrobe('home-outfit');
    final cap = const PetPackCatalog.bundled().findItem('lb_cap')!;
    await PetOutfitCache.save('home-outfit', [cap]);
    await tester.pumpWidget(_home('home-outfit'));
    expect(_art(tester), [_lbCap]);
    expect(calls, isEmpty);

    await service.equip(cap, wearing: false);
    await tester.pumpAndSettle();
    expect(_art(tester), isEmpty);
    expect(calls, ['DELETE /pet/wardrobe/hats/lb_cap']);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('pet_outfit.home-outfit'), '[]');

    await service.equip(cap, wearing: true);
    await tester.pumpAndSettle();
    expect(_art(tester), [_lbCap]);

    await tester.pumpWidget(_home('other-account'));
    expect(_art(tester), isEmpty);
  });

  test('A wardrobe response after sign-out cannot restore the cache', () async {
    SharedPreferences.setMockInitialValues({});
    final response = Completer<http.Response>();
    final started = Completer<void>();
    final service = HttpPetPackService(
      baseUrl: 'https://backend.example',
      supabaseUrl: 'https://database.example',
      supabasePublishableKey: 'test-key',
      auth: _Token(),
      client: MockClient((request) async {
        if (request.url.path.endsWith('/catalog')) {
          return http.Response('{}', 404);
        }
        started.complete();
        return response.future;
      }),
      userId: 'signed-out-wardrobe',
    );
    final rejected = expectLater(service.load(), throwsA(isA<PackProblem>()));
    await started.future;
    await PetOutfitCache.clear('signed-out-wardrobe');
    response.complete(_collectionWith('lb_cap'));
    await rejected;
    expect(PetOutfitCache.latest('signed-out-wardrobe'), isNull);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('pet_outfit.signed-out-wardrobe'), isFalse);
  });
}
