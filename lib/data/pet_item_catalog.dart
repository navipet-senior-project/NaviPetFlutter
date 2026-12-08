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
    this.imageUrl,
  });

  final String id;
  final String name;
  final PetItemCategory category;
  final String? asset;
  final String? imageUrl;
  final PetRarity rarity;
}

/// The artwork shares a canvas with the pet, so each item can be layered over it.
const petItemCatalog = <PetItem>[
  PetItem(
    'fih_calling_tee',
    'Bay Is Calling Tee',
    PetItemCategory.clothes,
    'assets/images/pet_items/navipet-11.png',
    rarity: PetRarity.uncommon,
  ),
  PetItem(
    'gold_lb_outfit',
    'Sports Outfit',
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
    'Gym Outfit',
    PetItemCategory.clothes,
    'assets/images/pet_items/navipet-10.png',
    rarity: PetRarity.epic,
  ),
];

const legacyWardrobeItems = [
  PetItem(
    'grad_cap',
    'Graduation Cap',
    PetItemCategory.hats,
    'assets/images/pet_items/navipet-4.png',
  ),
  PetItem(
    'csulb_tee',
    'CSULB Tee',
    PetItemCategory.clothes,
    'assets/images/pet_items/navipet-3.png',
  ),
];

class PetPackTier {
  const PetPackTier(
    this.rarity,
    this.weight,
    this.chance,
    this.duplicateRefund,
  );

  final PetRarity rarity;
  final int weight;
  final double chance;
  final int duplicateRefund;
}

class PetPackCatalog {
  const PetPackCatalog(this.items, List<PetPackTier> tiers) : _tiers = tiers;

  const PetPackCatalog.bundled() : items = petItemCatalog, _tiers = null;

  factory PetPackCatalog.fromJson(Map<String, dynamic> data) => PetPackCatalog(
    _itemsFromJson(data['items'] as List),
    List.unmodifiable([
      for (final tier in data['tiers'] as List)
        PetPackTier(
          PetRarity.values.byName(tier['rarity'] as String),
          tier['weight'] as int,
          (tier['chance'] as num).toDouble(),
          tier['duplicateRefund'] as int,
        ),
    ]),
  );

  factory PetPackCatalog.fromItemsJson(List<dynamic> items) =>
      PetPackCatalog(_itemsFromJson(items), const []);

  static List<PetItem> _itemsFromJson(List<dynamic> items) =>
      List.unmodifiable([
        for (final item in items)
          PetItem(
            item['itemId'] as String,
            item['name'] as String,
            PetItemCategory.values.byName(item['category'] as String),
            _bundledItem(item['itemId'] as String)?.asset,
            rarity: PetRarity.values.byName(item['rarity'] as String),
            imageUrl: item['imageUrl'] as String,
          ),
      ]);

  final List<PetItem> items;
  final List<PetPackTier>? _tiers;
  static final _bundledTiers = List<PetPackTier>.unmodifiable([
    for (final rarity in PetRarity.values)
      PetPackTier(rarity, rarity.weight, rarity.chance, rarity.duplicateRefund),
  ]);

  List<PetPackTier> get tiers => _tiers ?? _bundledTiers;

  static PetItem? _bundledItem(String id) => const [
    ...petItemCatalog,
    ...legacyWardrobeItems,
  ].where((item) => item.id == id).firstOrNull;

  PetItem? findItem(String id) =>
      items.where((item) => item.id == id).firstOrNull ?? _bundledItem(id);

  Iterable<PetItem> equippedItems(Iterable<String> ids) sync* {
    for (final id in ids) {
      if (findItem(id) case final item?) yield item;
    }
  }

  PetItem rewardItem(String id, PetRarity rarity) {
    final item = findItem(id);
    return PetItem(
      id,
      item?.name ?? id.replaceAll('_', ' '),
      item?.category ?? PetItemCategory.accessories,
      item?.asset,
      rarity: rarity,
      imageUrl: item?.imageUrl,
    );
  }
}
