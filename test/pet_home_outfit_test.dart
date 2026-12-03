import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:navipet/data/pet_pack_service.dart';
import 'package:navipet/widgets/pet_outfit_layers.dart';

void main() {
  testWidgets('Pet Home loads and refreshes a signed-in wardrobe', (
    tester,
  ) async {
    final initial = Completer<Iterable<String>>();
    final refreshed = Completer<Iterable<String>>();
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
    initial.complete(['lb_cap']);
    await tester.pump();
    expect(find.byType(Image), findsOneWidget);

    HttpPetPackService.wardrobeChanges.value++;
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(loads, 2);
    refreshed.complete(['lb_cap', 'eyepatch']);
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsNWidgets(2));
  });
}
