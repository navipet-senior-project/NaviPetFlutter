import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pet_item_catalog.dart';

/// The last outfit each account is known to wear, so Pet Home can draw it
/// without waiting for the server.
class PetOutfitCache {
  static final _outfits = <String, ({List<PetItem> items, bool confirmed})>{};

  static final _generations = <String, int>{};
  static final changes = ValueNotifier(0);

  static int generation(String? userId) => _generations[userId] ?? 0;

  static String _key(String userId) => 'pet_outfit.$userId';

  static List<PetItem>? latest(String userId) => _outfits[userId]?.items;

  static List<PetItem>? confirmed(String userId) => switch (_outfits[userId]) {
    (items: final items, confirmed: true) => items,
    _ => null,
  };

  /// Left over from an earlier run, so another device may have changed it.
  static Future<List<PetItem>> stored(String userId) async {
    final cached = latest(userId);
    if (cached != null) return cached;
    final session = generation(userId);
    List<PetItem>? items;
    try {
      final preferences = await SharedPreferences.getInstance();
      final saved = preferences.getString(_key(userId));
      if (saved != null) {
        items = List.unmodifiable([
          for (final item in jsonDecode(saved) as List)
            PetItem(
              item['id'] as String,
              item['name'] as String,
              PetItemCategory.values.byName(item['category'] as String),
              item['asset'] as String?,
              imageUrl: item['imageUrl'] as String?,
              // Absent in outfits stored by earlier builds.
              rarity: PetRarity.values.byName(
                item['rarity'] as String? ?? 'common',
              ),
            ),
        ]);
      }
    } catch (_) {
      // An unreadable cache only costs one server read.
    }
    if (generation(userId) != session) return const [];
    final latestItems = latest(userId);
    if (latestItems != null) return latestItems;
    if (items == null) return const [];
    _outfits[userId] = (items: items, confirmed: false);
    changes.value++;
    return items;
  }

  static Future<bool> save(
    String userId,
    List<PetItem> items, {
    bool confirmed = true,
  }) async {
    final snapshot = (
      items: List<PetItem>.unmodifiable(items),
      confirmed: confirmed,
    );
    _outfits[userId] = snapshot;
    changes.value++;
    try {
      final preferences = await SharedPreferences.getInstance();
      if (_outfits[userId] != snapshot) return false;
      return await preferences.setString(
        _key(userId),
        jsonEncode([
          for (final item in snapshot.items)
            {
              'id': item.id,
              'name': item.name,
              'category': item.category.name,
              'asset': item.asset,
              'imageUrl': item.imageUrl,
              'rarity': item.rarity.name,
            },
        ]),
      );
    } catch (_) {
      // The in-memory copy still serves this run.
      return false;
    }
  }

  static Future<void> clear(String userId) async {
    _generations[userId] = generation(userId) + 1;
    _outfits.remove(userId);
    changes.value++;
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.remove(_key(userId));
    } catch (_) {
      // Local state is already clear.
    }
  }
}
