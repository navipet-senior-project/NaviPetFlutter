enum PetItemCategory { hats, clothes, accessories }

class PetItem {
  const PetItem(this.id, this.name, this.category, this.asset);

  final String id;
  final String name;
  final PetItemCategory category;
  final String asset;
}

/// The artwork shares a canvas with the pet, so each item can be layered over it.
const petItemCatalog = <PetItem>[
  PetItem(
    'fih_calling_tee',
    'FIH Is Calling Tee',
    PetItemCategory.clothes,
    'assets/images/pet_items/navipet-11.png',
  ),
  PetItem(
    'gold_lb_outfit',
    'Gold LB Outfit',
    PetItemCategory.clothes,
    'assets/images/pet_items/navipet-2.png',
  ),
  PetItem(
    'gold_lb_shirt',
    'Gold LB Shirt',
    PetItemCategory.clothes,
    'assets/images/pet_items/navipet-3.png',
  ),
  PetItem(
    'graduation_cap',
    'Graduation Cap',
    PetItemCategory.hats,
    'assets/images/pet_items/navipet-4.png',
  ),
  PetItem(
    'lb_cap',
    'LB Cap',
    PetItemCategory.hats,
    'assets/images/pet_items/navipet-5.png',
  ),
  PetItem(
    'shades',
    'Shades',
    PetItemCategory.accessories,
    'assets/images/pet_items/navipet-6.png',
  ),
  PetItem(
    'skull_eyepatch',
    'Skull Eyepatch',
    PetItemCategory.accessories,
    'assets/images/pet_items/navipet-7.png',
  ),
  PetItem(
    'eyepatch',
    'Eyepatch',
    PetItemCategory.accessories,
    'assets/images/pet_items/navipet-8.png',
  ),
  PetItem(
    'cowboy_hat',
    'Cowboy Hat',
    PetItemCategory.hats,
    'assets/images/pet_items/navipet-9.png',
  ),
  PetItem(
    'purple_outfit',
    'Purple Outfit',
    PetItemCategory.clothes,
    'assets/images/pet_items/navipet-10.png',
  ),
];
