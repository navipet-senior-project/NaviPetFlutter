import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:navipet/data/auth_token_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:navipet/data/pet_item_catalog.dart';
import 'package:navipet/data/pet_pack_service.dart';
import 'package:navipet/screens/pet_customization_screen.dart';
import 'package:navipet/screens/pet_pack_screen.dart';
import 'package:navipet/screens/pet_pack_reveal.dart';
import 'package:navipet/widgets/pet_item_image.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _remoteHat = PetItem(
  'straw_hat',
  'Straw Hat',
  PetItemCategory.hats,
  null,
  rarity: PetRarity.epic,
  imageUrl: 'https://art.example/straw_hat.png',
);

class _Token implements AuthTokenProvider {
  @override
  Future<String?> token({bool forceRefresh = false}) async => 'test-token';
}

class _Collection {
  PetItem item = petItemCatalog.firstWhere(
    (item) => item.id == 'graduation_cap',
  );
  List<PetItem>? catalogItems;
  bool failEquip = false;
  Completer<void>? equipGate;
  int balance = 400;
  int unopened = 0;
  final owned = <String>{'grad_cap'};
  final equipped = <String, String>{};
  final calls = <String>[];

  Future<http.Response> respond(http.Request request) async {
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
      case 'GET /pet/packs/catalog':
        expect(request.url.host, 'backend.example');
        final items = catalogItems;
        if (items == null) return http.Response('Not found', 404);
        return _json({
          'tiers': [
            {'rarity': 'epic', 'weight': 2, 'chance': 1, 'duplicateRefund': 13},
          ],
          'items': [
            for (final item in items)
              {
                'itemId': item.id,
                'name': item.name,
                'category': item.category.name,
                'rarity': item.rarity.name,
                'imageUrl':
                    item.imageUrl ?? 'https://art.example/${item.id}.png',
              },
          ],
        });
      case 'POST /pet/packs/buy':
        final quantity = (jsonDecode(request.body) as Map)['quantity'] as int;
        balance -= 20 * quantity;
        unopened += quantity;
        return _json({'balance': balance, 'unopened': unopened});
      case 'POST /rest/v1/rpc/open_pet_packs_v3':
        expect(request.url.host, 'database.example');
        expect(request.headers['apikey'], 'test-key');
        final quantity = (jsonDecode(request.body) as Map)['p_quantity'] as int;
        if (quantity > unopened) return _json({'status': 'insufficient'});
        final rewards = <Map<String, Object>>[];
        for (var i = 0; i < quantity; i++) {
          final duplicate = !owned.add(item.id);
          final refund = duplicate ? item.rarity.duplicateRefund : 0;
          balance += refund;
          rewards.add({
            'item': item.id,
            'rarity': item.rarity.name,
            'duplicate': duplicate,
            'refund': refund,
          });
        }
        unopened -= quantity;
        return _json({
          'status': 'ok',
          'rewards': rewards,
          'unopened': unopened,
          'balance': balance,
        });
      case 'PUT /pet/wardrobe':
        await equipGate?.future;
        if (failEquip) return http.Response('', 500);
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

HttpPetPackService _serviceFor(_Collection collection) {
  final client = MockClient((request) async => collection.respond(request));
  addTearDown(client.close);
  return HttpPetPackService(
    baseUrl: 'https://backend.example',
    supabaseUrl: 'https://database.example',
    supabasePublishableKey: 'test-key',
    auth: _Token(),
    client: client,
  );
}

Finder _tile(String id) => find.byKey(ValueKey('closet-item-$id'));

Finder _worn(String id) =>
    find.descendant(of: _tile(id), matching: find.byIcon(Icons.check_rounded));

void main() {
  for (final failEquip in [false, true]) {
    testWidgets(
      'Reopened closet handles a pending outfit save (fails: $failEquip)',
      (tester) async {
        final gate = Completer<void>();
        final collection = _Collection()
          ..owned.add('graduation_cap')
          ..equipGate = gate
          ..failEquip = failEquip;
        Widget closet() => MaterialApp(
          home: PetCustomizationScreen(
            wardrobe: true,
            service: _serviceFor(collection),
          ),
        );

        await tester.pumpWidget(closet());
        await tester.pumpAndSettle();
        await tester.tap(_tile('graduation_cap'));
        await tester.pump();
        expect(collection.calls, contains('PUT /pet/wardrobe'));

        await tester.pumpWidget(const SizedBox.shrink());
        collection.calls.clear();
        await tester.pumpWidget(closet());
        await tester.pump(const Duration(milliseconds: 100));
        // The new screen waits for the save: nothing to tap, nothing stale.
        expect(_tile('graduation_cap'), findsNothing);
        expect(collection.calls, isNot(contains('GET /pet/packs')));

        gate.complete();
        await tester.pumpAndSettle();
        expect(
          _worn('graduation_cap'),
          failEquip ? findsNothing : findsOneWidget,
        );
        expect(find.text('Refresh'), findsNothing);
        expect(tester.takeException(), isNull);

        if (failEquip) {
          collection.failEquip = false;
          await tester.tap(_tile('graduation_cap'));
          await tester.pumpAndSettle();
          expect(_worn('graduation_cap'), findsOneWidget);
        }
      },
    );
  }

  testWidgets('Closet grid scrolls under a pet preview that stays put', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final collection = _Collection();
    await tester.pumpWidget(
      MaterialApp(
        home: PetCustomizationScreen(
          wardrobe: true,
          service: _serviceFor(collection),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Clothes slot, change'));
    await tester.pumpAndSettle();
    expect(_tile('fih_calling_tee'), findsOneWidget);

    // Locked items do nothing.
    await tester.tap(_tile('fih_calling_tee'));
    await tester.pumpAndSettle();
    expect(collection.calls, isNot(contains('PUT /pet/wardrobe')));

    final preview = find.byKey(const ValueKey('closet-preview'));
    final before = tester.getRect(preview);
    final tileBefore = tester.getTopLeft(_tile('fih_calling_tee')).dy;
    await tester.drag(_tile('fih_calling_tee'), const Offset(0, -150));
    await tester.pumpAndSettle();
    expect(tester.getRect(preview), before);
    expect(
      tester.getTopLeft(_tile('fih_calling_tee')).dy,
      lessThan(tileBefore),
    );
  });

  testWidgets('Closet fits at 320×568 with 2× text', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(2)),
          child: child!,
        ),
        home: PetCustomizationScreen(
          wardrobe: true,
          service: _serviceFor(_Collection()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final balance = tester.renderObject<RenderBox>(find.text('400 gems'));
    expect(
      balance.size.height,
      greaterThanOrEqualTo(balance.getMaxIntrinsicHeight(double.infinity)),
      reason: 'the balance is clipped',
    );
    for (final tab in ['Hats', 'Clothes', 'Accessories']) {
      await tester.tap(find.text(tab));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Locked items come from ripping packs'),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Closet takes the keyboard and survives an error in landscape', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(568, 320));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(2)),
          child: child!,
        ),
        home: PetCustomizationScreen(
          wardrobe: true,
          service: _serviceFor(_Collection()..failEquip = true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final preview = find.byKey(const ValueKey('closet-preview'));
    final before = tester.getRect(preview);
    await tester.scrollUntilVisible(
      _tile('grad_cap'),
      80,
      scrollable: find.byType(Scrollable).first,
    );
    Focus.of(
      tester.element(
        find.descendant(of: _tile('grad_cap'), matching: find.byType(Column)),
      ),
    ).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(tester.getRect(preview), before);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 2000));
    await tester.pumpAndSettle();
    expect(find.text('Refresh'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('A failed save stays visible in a scrolled grid', (tester) async {
    await tester.binding.setSurfaceSize(const Size(667, 375));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: PetCustomizationScreen(
          wardrobe: true,
          service: _serviceFor(_Collection()..failEquip = true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Scroll the top of the grid away, then tap what is left of the first tile.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -100));
    await tester.pumpAndSettle();
    await tester.tapAt(
      tester.getBottomLeft(_tile('grad_cap')) + const Offset(30, -12),
    );
    await tester.pumpAndSettle();
    expect(find.text('Refresh').hitTestable(), findsOneWidget);
  });

  testWidgets('Closet slots stay 48px wide on a small phone', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(padding: const EdgeInsets.only(top: 20)),
          child: child!,
        ),
        home: PetCustomizationScreen(
          wardrobe: true,
          service: _serviceFor(_Collection()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final slot = find
        .descendant(
          of: find.bySemanticsLabel('Hat slot, change'),
          matching: find.byType(InkWell),
        )
        .first;
    expect(tester.getRect(slot).width, greaterThanOrEqualTo(48));
  });

  test('A worn server item stays listed when the catalog fails', () async {
    SharedPreferences.setMockInitialValues({});
    final collection = _Collection()
      ..owned.add(_remoteHat.id)
      ..equipped['hats'] = _remoteHat.id
      ..catalogItems = [_remoteHat];
    HttpPetPackService service() {
      final client = MockClient((request) async => collection.respond(request));
      addTearDown(client.close);
      return HttpPetPackService(
        baseUrl: 'https://backend.example',
        supabaseUrl: 'https://database.example',
        supabasePublishableKey: 'test-key',
        auth: _Token(),
        client: client,
        userId: 'catalog-down',
      );
    }

    await service().load();
    collection.catalogItems = null;
    final state = await service().load();
    final item = state.catalog.items.singleWhere((i) => i.id == _remoteHat.id);
    expect(item.rarity, PetRarity.epic);
    expect(item.imageUrl, _remoteHat.imageUrl);
  });

  test(
    'Catalog metadata keeps bundled art and the roll decides rarity',
    () async {
      final collection = _Collection()..unopened = 1;
      collection.catalogItems = [
        PetItem(
          collection.item.id,
          'Commencement Cap',
          PetItemCategory.hats,
          null,
          rarity: PetRarity.epic,
        ),
      ];
      final service = _serviceFor(collection);

      final state = await service.load();
      expect(state.catalog.items.single.rarity, PetRarity.epic);
      expect(state.catalog.tiers.single.weight, 2);

      final reward = (await service.open(1)).rewards.single.item;
      expect(reward.name, 'Commencement Cap');
      expect(reward.asset, collection.item.asset);
      expect(reward.rarity, PetRarity.uncommon);
    },
  );

  test('An unknown roll survives a catalog 404', () async {
    final service = _serviceFor(
      _Collection()
        ..item = _remoteHat
        ..unopened = 1,
    );

    final state = await service.load();
    expect(state.catalog.items, petItemCatalog);

    final reward = (await service.open(1)).rewards.single.item;
    expect(reward.id, _remoteHat.id);
    expect(reward.rarity, PetRarity.epic);
    expect(petItemImageProvider(reward), isNull);
  });

  testWidgets('Server-only hat appears in the index, reveal and wardrobe', (
    tester,
  ) async {
    final collection = _Collection()
      ..unopened = 1
      ..item = _remoteHat
      ..catalogItems = [_remoteHat];
    final service = _serviceFor(collection);
    final router = GoRouter(
      initialLocation: '/pet/pack',
      routes: [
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
    await tester.binding.setSurfaceSize(const Size(440, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Pack Index'));
    await tester.pumpAndSettle();
    expect(
      find.text('EPIC · 100.00% · 13 gems back for duplicates'),
      findsOneWidget,
    );
    expect(find.text(_remoteHat.name), findsOneWidget);
    expect(find.textContaining('COMMON ·'), findsNothing);
    await tester.tapAt(const Offset(10, 100));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open a pack'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Tear open'));
    await tester.pumpAndSettle();
    expect(find.text(_remoteHat.name), findsOneWidget);
    expect(
      tester
          .widget<Image>(
            find.byWidgetPredicate(
              (widget) =>
                  widget is Image &&
                  widget.image == NetworkImage(_remoteHat.imageUrl!),
            ),
          )
          .image,
      NetworkImage(_remoteHat.imageUrl!),
    );
    expect(find.byIcon(Icons.broken_image_outlined), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Customize'));
    await tester.pumpAndSettle();
    expect(find.text(_remoteHat.name), findsOneWidget);
    expect(find.text('Graduation Cap'), findsOneWidget);
    await tester.tap(_tile(_remoteHat.id));
    await tester.pumpAndSettle();
    expect(_worn(_remoteHat.id), findsOneWidget);
    expect(collection.equipped['hats'], _remoteHat.id);
  });
  for (final (name, count, duplicate) in [
    ('single pack', 1, false),
    ('duplicate pack', 1, true),
    ('ten packs', 10, true),
  ]) {
    testWidgets('$name fits at 320×568 with 2× text', (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final item = petItemCatalog.firstWhere(
        (item) => item.rarity == PetRarity.legendary,
      );
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(2)),
            child: child!,
          ),
          home: PetPackReveal(
            opening: PackOpening(
              List.filled(
                count,
                PackReward(
                  item,
                  duplicate,
                  duplicate ? item.rarity.duplicateRefund : 0,
                ),
              ),
              500,
              0,
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Tear open'));
      await tester.pump();
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);
      }
      final done = find.text('Done').hitTestable();
      expect(done, findsOneWidget);
      final ending = find.text(
        count == 10
            ? '+${count * item.rarity.duplicateRefund} gems'
            : duplicate
            ? '+${item.rarity.duplicateRefund}'
            : 'Added to your wardrobe',
      );
      expect(ending.hitTestable(), findsOneWidget);
      expect(
        tester.getBottomRight(ending).dy,
        lessThan(tester.getTopLeft(done).dy),
      );
    });
  }

  testWidgets('Reduced motion goes straight to the duplicate refund', (
    tester,
  ) async {
    final item = petItemCatalog.firstWhere(
      (item) => item.rarity == PetRarity.rare,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: PetPackReveal(
            opening: PackOpening(
              [PackReward(item, true, item.rarity.duplicateRefund)],
              106,
              0,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('+6 gems'), findsOneWidget);
    expect(
      find.text('Duplicate! Converted to +6 gems').hitTestable(),
      findsOneWidget,
    );
    expect(find.text('Duplicates turn into gems'), findsOneWidget);
    for (final rarity in PetRarity.values) {
      expect(find.text('+${rarity.duplicateRefund}'), findsOneWidget);
    }
    expect(find.text('106'), findsOneWidget);
    expect(find.text('Done').hitTestable(), findsOneWidget);
    expect(find.text('Tear open'), findsNothing);
  });

  testWidgets('Duplicate reveal uses the catalog refund table', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: PetPackReveal(
            opening: PackOpening(
              [PackReward(_remoteHat, true, 13)],
              113,
              0,
              catalog: PetPackCatalog(
                [_remoteHat],
                [PetPackTier(PetRarity.epic, 2, 1, 13)],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('+13 gems'), findsOneWidget);
    expect(find.text('+13'), findsOneWidget);
    expect(find.text('+10'), findsNothing);
  });

  test(
    'Opening is capped at ten packs and keeps every duplicate refund',
    () async {
      final collection = _Collection()..unopened = 11;
      final client = MockClient((request) async => collection.respond(request));
      addTearDown(client.close);
      final service = HttpPetPackService(
        baseUrl: 'https://backend.example',
        supabaseUrl: 'https://database.example',
        supabasePublishableKey: 'test-key',
        auth: _Token(),
        client: client,
      );

      await expectLater(service.open(11), throwsA(isA<PackProblem>()));
      final opening = await service.open(10);
      expect(opening.rewards, hasLength(10));
      expect(opening.unopened, 1);
      expect(opening.totalRefund, 36);
      expect(opening.balance, 436);
      expect(
        collection.calls.where(
          (call) => call == 'POST /rest/v1/rpc/open_pet_packs_v3',
        ),
        hasLength(1),
      );
    },
  );

  testWidgets(
    'A left-to-right tear keeps the card neutral until the flip reveals rarity',
    (tester) async {
      final common = petItemCatalog.firstWhere(
        (item) => item.rarity == PetRarity.common,
      );
      final epic = petItemCatalog.firstWhere(
        (item) => item.rarity == PetRarity.epic,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: PetPackReveal(
            opening: PackOpening(
              [PackReward(common, false, 0), PackReward(epic, false, 0)],
              100,
              0,
            ),
          ),
        ),
      );
      // The sealed pack sways until the swipe completes.
      await tester.pump(const Duration(milliseconds: 200));
      final swipe = tester.getRect(
        find.byKey(const ValueKey('pack-tear-swipe')),
      );
      final left = Offset(swipe.left + 8, swipe.top + 22);
      final right = Offset(swipe.right - 8, swipe.top + 22);

      await tester.dragFrom(right, left - right);
      await tester.pump();
      await tester.dragFrom(left, (right - left) * .45);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Tear open'), findsOneWidget);

      await tester.dragFrom(left, right - left);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 430));
      final card = find.byKey(const ValueKey('pack-reward-card'));
      Color cardColor() {
        final decoration =
            tester.widget<Container>(card).decoration! as BoxDecoration;
        return (decoration.border! as Border).top.color;
      }

      // Face-down cards stay neutral so the rarity is not spoiled.
      final neutral = const Color(0xB3FFFFFF);
      expect(cardColor(), neutral);
      expect(find.text('Skip'), findsOneWidget);
      expect(find.text(epic.name), findsNothing);
      await tester.pump(const Duration(seconds: 4));
      expect(cardColor(), neutral);
      expect(find.text(epic.name), findsNothing);
      await tester.pumpAndSettle();
      expect(cardColor(), const Color(0xFFB478FF));
      expect(find.text('2 packs opened'), findsOneWidget);
      expect(find.text('EPIC best pull'), findsOneWidget);
    },
  );

  testWidgets('Done stays on screen after revealing ten packs', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final common = petItemCatalog.firstWhere(
      (item) => item.rarity == PetRarity.common,
    );
    final epic = petItemCatalog.firstWhere(
      (item) => item.rarity == PetRarity.epic,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: PetPackReveal(
          opening: PackOpening(
            [
              for (var i = 0; i < 9; i++)
                PackReward(common, i > 0, i > 0 ? 2 : 0),
              PackReward(epic, false, 0),
            ],
            100,
            0,
          ),
        ),
      ),
    );
    expect(find.text('84'), findsOneWidget);
    await tester.tap(find.text('Tear open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Skip').hitTestable(), findsOneWidget);
    expect(find.text('Opening 10 packs…'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 7300));
    expect(find.text('DUPLICATE'), findsNWidgets(8));
    await tester.pumpAndSettle();
    expect(find.text('Done').hitTestable(), findsOneWidget);
    expect(find.text('10 packs opened'), findsOneWidget);
    expect(find.text('2 new'), findsOneWidget);
    expect(find.text('8 duplicates'), findsOneWidget);
    expect(find.text('+16 gems'), findsOneWidget);
    expect(find.text('100'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Skip credits every duplicate and jumps to Done', (tester) async {
    final item = petItemCatalog.firstWhere(
      (item) => item.rarity == PetRarity.rare,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: PetPackReveal(
          opening: PackOpening(
            List.filled(
              10,
              PackReward(item, true, item.rarity.duplicateRefund),
            ),
            106,
            0,
          ),
        ),
      ),
    );
    expect(find.text('46'), findsOneWidget);
    await tester.tap(find.text('Tear open'));
    await tester.pump();
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.text('106'), findsOneWidget);
    expect(find.text('0 new'), findsOneWidget);
    expect(find.text('10 duplicates'), findsOneWidget);
    expect(find.text('+60 gems'), findsOneWidget);
    expect(find.text('Done').hitTestable(), findsOneWidget);
    expect(find.text('Skip'), findsNothing);
  });

  testWidgets('Buy a bundle, reveal a reward and wear it in the wardrobe', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final collection = _Collection();
    final client = MockClient((request) async => collection.respond(request));
    addTearDown(client.close);
    final service = HttpPetPackService(
      baseUrl: 'https://backend.example',
      supabaseUrl: 'https://database.example',
      supabasePublishableKey: 'test-key',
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
    expect(tester.getSize(find.byType(FinStylePack)), const Size(164, 205));
    expect(tester.takeException(), isNull);
    await tester.binding.setSurfaceSize(const Size(440, 1000));
    await tester.pumpAndSettle();
    expect(find.text('1 pack'), findsOneWidget);
    expect(find.text('5 packs'), findsOneWidget);
    expect(find.text('10 packs'), findsOneWidget);
    await tester.tap(find.byTooltip('Pack Index'));
    await tester.pumpAndSettle();
    expect(find.text('Pack Index'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^COMMON ·')), findsOneWidget);
    expect(find.textContaining(RegExp(r'^UNCOMMON ·')), findsOneWidget);
    await tester.tapAt(const Offset(10, 100));
    await tester.pumpAndSettle();

    await tester.tap(find.text('100 gems'));
    await tester.pumpAndSettle();
    expect(find.text('300 gems'), findsOneWidget);
    await tester.tap(find.text('My Packs (5)'));
    await tester.pumpAndSettle();
    expect(find.text('5 unopened'), findsOneWidget);

    await tester.tap(find.text('Open a pack'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Tear open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.text(collection.item.name), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text(collection.item.name), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('4 unopened'), findsOneWidget);

    await tester.tap(find.text('Open max (4)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Tear open'));
    await tester.pumpAndSettle();
    expect(find.text('0 new'), findsOneWidget);
    expect(find.text('4 duplicates'), findsOneWidget);
    expect(find.text('+16 gems'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('0 unopened'), findsOneWidget);
    expect(find.text('316 gems'), findsOneWidget);

    await tester.tap(find.text('Customize'));
    await tester.pumpAndSettle();
    expect(find.text('Hats'), findsOneWidget);
    expect(find.text('Graduation Cap'), findsOneWidget);
    await tester.tap(find.text('Clothes'));
    await tester.pumpAndSettle();
    expect(find.text('Gold LB Shirt'), findsOneWidget);
    expect(find.text('Bay Is Calling Tee'), findsOneWidget);
    await tester.tap(find.text('Accessories'));
    await tester.pumpAndSettle();
    expect(find.text('Shades'), findsOneWidget);
    await tester.tap(find.text('Hats'));
    await tester.pumpAndSettle();
    await tester.tap(_tile('graduation_cap'));
    await tester.pumpAndSettle();
    expect(_worn('graduation_cap'), findsOneWidget);

    router.go('/pet/pack');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Customize'));
    await tester.pumpAndSettle();
    expect(_worn('graduation_cap'), findsOneWidget);
    await tester.tap(_tile('graduation_cap'));
    await tester.pumpAndSettle();
    expect(_worn('graduation_cap'), findsNothing);
    expect(
      collection.calls,
      containsAllInOrder([
        'POST /pet/packs/buy',
        'POST /rest/v1/rpc/open_pet_packs_v3',
        'PUT /pet/wardrobe',
        'DELETE /pet/wardrobe/hats/graduation_cap',
      ]),
    );
  });
}
