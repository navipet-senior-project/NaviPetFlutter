enum PetItemCategory { hats, clothes, accessories }

enum PetRarity { common, uncommon, rare, epic, legendary }

extension PetRarityDetails on PetRarity {
  int get weight => switch (this) {
    PetRarity.common => 16,
    PetRarity.uncommon => 8,
    PetRarity.rare => 4,
    PetRarity.epic => 2,
    PetRarity.legendary => 1,
  };

  double get chance => weight / 31;

  int get duplicateRefund => switch (this) {
    PetRarity.common => 2,
    PetRarity.uncommon => 4,
    PetRarity.rare => 6,
    PetRarity.epic => 10,
    PetRarity.legendary => 20,
  };
}

class PetItem {
  const PetItem(
    this.id,
    this.name,
    this.category,
    this.asset, {
    this.rarity = PetRarity.common,
  });

  final String id;
  final String name;
  final PetItemCategory category;
  final String asset;
  final PetRarity rarity;
}

/// The artwork shares a canvas with the pet, so each item can be layered over it.
const petItemCatalog = <PetItem>[
  PetItem(
    'fih_calling_tee',
    'FIH Is Calling Tee',
    PetItemCategory.clothes,
    'assets/images/pet_items/navipet-11.png',
    rarity: PetRarity.uncommon,
  ),
  PetItem(
    'gold_lb_outfit',
    'Gold LB Outfit',
    PetItemCategory.clothes,
    'assets/images/pet_items/navipet-2.png',
    rarity: PetRarity.legendary,
  ),
  PetItem(
    'gold_lb_shirt',
    'Gold LB Shirt',
    PetItemCategory.clothes,
    'assets/images/pet_items/navipet-3.png',
    rarity: PetRarity.common,
  ),
  PetItem(
    'graduation_cap',
    'Graduation Cap',
    PetItemCategory.hats,
    'assets/images/pet_items/navipet-4.png',
    rarity: PetRarity.uncommon,
  ),
  PetItem(
    'lb_cap',
    'LB Cap',
    PetItemCategory.hats,
    'assets/images/pet_items/navipet-5.png',
    rarity: PetRarity.common,
  ),
  PetItem(
    'shades',
    'Shades',
    PetItemCategory.accessories,
    'assets/images/pet_items/navipet-6.png',
    rarity: PetRarity.uncommon,
  ),
  PetItem(
    'skull_eyepatch',
    'Skull Eyepatch',
    PetItemCategory.accessories,
    'assets/images/pet_items/navipet-7.png',
    rarity: PetRarity.rare,
  ),
  PetItem(
    'eyepatch',
    'Eyepatch',
    PetItemCategory.accessories,
    'assets/images/pet_items/navipet-8.png',
    rarity: PetRarity.common,
  ),
  PetItem(
    'cowboy_hat',
    'Cowboy Hat',
    PetItemCategory.hats,
    'assets/images/pet_items/navipet-9.png',
    rarity: PetRarity.rare,
  ),
  PetItem(
    'purple_outfit',
    'Purple Outfit',
    PetItemCategory.clothes,
    'assets/images/pet_items/navipet-10.png',
    rarity: PetRarity.epic,
  ),
];
