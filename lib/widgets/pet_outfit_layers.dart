import 'package:flutter/material.dart';

import '../data/pet_item_catalog.dart';
import '../data/pet_outfit_cache.dart';
import 'pet_item_image.dart';

Iterable<Widget> petOutfitLayers(Iterable<PetItem> equipped) sync* {
  for (final category in [
    PetItemCategory.clothes,
    PetItemCategory.hats,
    PetItemCategory.accessories,
  ]) {
    for (final item in equipped) {
      if (item.category == category) {
        yield PetItemImage(item: item, onPet: true);
      }
    }
  }
}

class PetHomeOutfit extends StatelessWidget {
  const PetHomeOutfit({super.key, required this.userId});

  final String? userId;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: PetOutfitCache.changes,
    builder: (context, _, _) {
      final user = userId;
      final items = user == null ? null : PetOutfitCache.latest(user);
      return Stack(
        fit: StackFit.expand,
        children: [...petOutfitLayers(items ?? const [])],
      );
    },
  );
}
