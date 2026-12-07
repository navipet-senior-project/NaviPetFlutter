import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:navipet/data/pet_item_catalog.dart';
import 'package:navipet/data/pet_pack_service.dart';
import 'package:navipet/widgets/pet_outfit_layers.dart';

void main() {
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
