import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:navipet/data/auth_token_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:navipet/data/pet_item_catalog.dart';
import 'package:navipet/data/pet_pack_service.dart';
import 'package:navipet/screens/pet_customization_screen.dart';
import 'package:navipet/screens/pet_pack_screen.dart';

class _Token implements AuthTokenProvider {
  @override
  Future<String?> token({bool forceRefresh = false}) async => 'test-token';
}

class _Collection {
  final item = petItemCatalog.firstWhere((item) => item.id == 'graduation_cap');
  int balance = 400;
  int unopened = 0;
  final owned = <String>{'grad_cap'};
  final equipped = <String, String>{};
  final calls = <String>[];

  http.Response respond(http.Request request) {
    expect(request.headers['Authorization'], 'Bearer test-token');
    final route = '${request.method} ${request.url.path}';
    calls.add(route);
    switch (route) {
      case 'GET /pet/packs':
        return _json({
          'balance': balance,
          'unopened': unopened,
          'owned': owned.toList(),
          'equipped': [
            for (final entry in equipped.entries)
              {'category': entry.key, 'outfit_id': entry.value},
          ],
        });
      case 'POST /pet/packs/buy':
        final quantity = (jsonDecode(request.body) as Map)['quantity'] as int;
        balance -= 20 * quantity;
        unopened += quantity;
        return _json({'balance': balance, 'unopened': unopened});
      case 'POST /pet/packs/open':
        expect(jsonDecode(request.body), {'catalogVersion': 2});
        unopened--;
        return _json({
          'item': item.id,
          'unopened': unopened,
          'duplicate': !owned.add(item.id),
        });
      case 'PUT /pet/wardrobe':
        expect(jsonDecode(request.body), {
          'category': 'hats',
          'itemId': item.id,
        });
        equipped['hats'] = item.id;
        return http.Response('', 204);
      case 'DELETE /pet/wardrobe/hats/graduation_cap':
        equipped.remove('hats');
        return http.Response('', 204);
      default:
        throw StateError('Unexpected request: $route');
    }
  }

  http.Response _json(Object data) => http.Response(jsonEncode(data), 200);
}

void main() {
  testWidgets('Buy a bundle, reveal a reward and wear it in the wardrobe', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(440, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final collection = _Collection();
    final client = MockClient((request) async => collection.respond(request));
    addTearDown(client.close);
    final service = HttpPetPackService(
      baseUrl: 'https://backend.example',
      auth: _Token(),
      client: client,
    );
    final router = GoRouter(
      initialLocation: '/pet/shop',
      routes: [
        GoRoute(
          path: '/pet/shop',
          builder: (_, _) => PetCustomizationScreen(service: service),
        ),
        GoRoute(
          path: '/pet/pack',
          builder: (_, _) => PetPackScreen(service: service),
        ),
        GoRoute(
          path: '/pet/customize',
          builder: (_, _) =>
              PetCustomizationScreen(wardrobe: true, service: service),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    expect(find.text('1 pack'), findsOneWidget);
    expect(find.text('5 packs'), findsOneWidget);
    expect(find.text('10 packs'), findsOneWidget);

    await tester.tap(find.text('100 gems'));
    await tester.pumpAndSettle();
    expect(find.text('300 gems'), findsOneWidget);
    await tester.tap(find.text('My Packs (5)'));
    await tester.pumpAndSettle();
    expect(find.text('5 unopened'), findsOneWidget);

    await tester.tap(find.text('Open a pack'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tear open'));
    await tester.pumpAndSettle();
    expect(find.text(collection.item.name), findsNothing);
    await tester.tap(find.text('Flip card'));
    await tester.pumpAndSettle();
    expect(find.text(collection.item.name), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('4 unopened'), findsOneWidget);

    await tester.tap(find.text('Customize'));
    await tester.pumpAndSettle();
    expect(find.text('Hats'), findsOneWidget);
    expect(find.text('Graduation Cap'), findsOneWidget);
    await tester.tap(find.text('Clothes'));
    await tester.pumpAndSettle();
    expect(find.text('Gold LB Shirt'), findsOneWidget);
    expect(find.text('FIH Is Calling Tee'), findsOneWidget);
    await tester.tap(find.text('Accessories'));
    await tester.pumpAndSettle();
    expect(find.text('Shades'), findsOneWidget);
    await tester.tap(find.text('Hats'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wear'));
    await tester.pumpAndSettle();
    expect(find.text('Wearing'), findsOneWidget);

    router.go('/pet/pack');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Customize'));
    await tester.pumpAndSettle();
    expect(find.text('Wearing'), findsOneWidget);
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(find.text('Wear'), findsOneWidget);
    expect(
      collection.calls,
      containsAllInOrder([
        'POST /pet/packs/buy',
        'POST /pet/packs/open',
        'PUT /pet/wardrobe',
        'DELETE /pet/wardrobe/hats/graduation_cap',
      ]),
    );
  });
}
