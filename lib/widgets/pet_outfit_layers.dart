import 'package:flutter/material.dart';

import '../data/pet_item_catalog.dart';
import '../data/pet_pack_service.dart';

import 'pet_item_image.dart';

Iterable<Widget> petOutfitLayers(Iterable<PetItem> equipped) sync* {
  for (final category in [
    PetItemCategory.clothes,
    PetItemCategory.hats,
    PetItemCategory.accessories,
  ]) {
    for (final item in equipped) {
      if (item.category == category) yield PetItemImage(item: item);
    }
  }
}

class PetHomeOutfit extends StatefulWidget {
  const PetHomeOutfit({super.key, this.loadOutfit});

  final Future<Iterable<PetItem>> Function()? loadOutfit;

  @override
  State<PetHomeOutfit> createState() => _PetHomeOutfitState();
}

class _PetHomeOutfitState extends State<PetHomeOutfit> {
  late Future<Iterable<PetItem>> _outfit;

  @override
  void initState() {
    super.initState();
    _outfit = _loadOutfit();
    HttpPetPackService.wardrobeChanges.addListener(_refresh);
  }

  Future<Iterable<PetItem>> _loadOutfit() async {
    final loadOutfit = widget.loadOutfit;
    if (loadOutfit != null) return loadOutfit();
    final service = HttpPetPackService.current();
    if (service == null) return const [];
    final (equipped, catalog) = await (
      service.loadEquipped(),
      service.loadCatalog(),
    ).wait;
    return catalog.equippedItems(equipped.values);
  }

  void _refresh() {
    final outfit = _loadOutfit();
    setState(() {
      _outfit = outfit;
    });
  }

  @override
  void dispose() {
    HttpPetPackService.wardrobeChanges.removeListener(_refresh);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Iterable<PetItem>>(
    future: _outfit,
    builder: (context, snapshot) => Stack(
      fit: StackFit.expand,
      children: [...petOutfitLayers(snapshot.data ?? const [])],
    ),
  );
}
