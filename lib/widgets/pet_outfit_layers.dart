import 'package:flutter/material.dart';

import '../data/pet_item_catalog.dart';
import '../data/pet_pack_service.dart';

const legacyWardrobeItems = [
  PetItem(
    'grad_cap',
    'Graduation Cap',
    PetItemCategory.hats,
    'assets/images/pet_items/navipet-4.png',
  ),
  PetItem(
    'beach_hat',
    'Beach Hat',
    PetItemCategory.hats,
    'assets/images/pet_items/navipet-9.png',
  ),
  PetItem(
    'csulb_tee',
    'CSULB Tee',
    PetItemCategory.clothes,
    'assets/images/pet_items/navipet-3.png',
  ),
];

Iterable<Widget> petOutfitLayers(Iterable<String> equipped) sync* {
  for (final category in [
    PetItemCategory.clothes,
    PetItemCategory.hats,
    PetItemCategory.accessories,
  ]) {
    for (final item in [...petItemCatalog, ...legacyWardrobeItems]) {
      if (item.category == category && equipped.contains(item.id)) {
        yield Image.asset(
          item.asset,
          fit: BoxFit.contain,
          excludeFromSemantics: true,
        );
      }
    }
  }
}

class PetHomeOutfit extends StatefulWidget {
  const PetHomeOutfit({super.key, this.loadOutfit});

  final Future<Iterable<String>> Function()? loadOutfit;

  @override
  State<PetHomeOutfit> createState() => _PetHomeOutfitState();
}

class _PetHomeOutfitState extends State<PetHomeOutfit> {
  Future<Iterable<String>>? _outfit;

  @override
  void initState() {
    super.initState();
    _outfit = _loadOutfit();
    HttpPetPackService.wardrobeChanges.addListener(_refresh);
  }

  Future<Iterable<String>>? _loadOutfit() {
    final loadOutfit = widget.loadOutfit;
    if (loadOutfit != null) return loadOutfit();
    final service = HttpPetPackService.current();
    return service?.loadEquipped().then((equipped) => equipped.values);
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
  Widget build(BuildContext context) => FutureBuilder<Iterable<String>>(
    future: _outfit,
    builder: (context, snapshot) => Stack(
      fit: StackFit.expand,
      children: [...petOutfitLayers(snapshot.data ?? const [])],
    ),
  );
}
