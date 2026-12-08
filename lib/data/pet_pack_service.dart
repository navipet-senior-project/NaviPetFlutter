import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_config.dart';
import 'auth_token_provider.dart';
import 'pet_item_catalog.dart';
import 'pet_outfit_cache.dart';

class PetPackState {
  const PetPackState(
    this.balance,
    this.unopened,
    this.owned,
    this.equipped, {
    this.catalog = const PetPackCatalog.bundled(),
    this.packPrices = const {1: 20, 5: 100, 10: 200},
  });

  final PetPackCatalog catalog;
  final int balance;
  final int unopened;
  final Map<int, int> packPrices;
  final Set<String> owned;
  final Map<PetItemCategory, String> equipped;
}

class PackReward {
  const PackReward(this.item, this.duplicate, this.refund);

  final PetItem item;
  final bool duplicate;
  final int refund;
}

class PackOpening {
  const PackOpening(this.rewards, this.balance, this.unopened, {this.catalog});

  final PetPackCatalog? catalog;

  final List<PackReward> rewards;
  final int balance;
  final int unopened;

  PetRarity get rarest => rewards
      .map((reward) => reward.item.rarity)
      .reduce((a, b) => a.index > b.index ? a : b);

  int get totalRefund => rewards.fold(0, (sum, reward) => sum + reward.refund);
}

abstract interface class PetPackService {
  Future<PetPackState> load();
  Future<PetPackState> buy(int quantity);
  Future<PackOpening> open(int count);
  Future<void> equip(PetItem item, {required bool wearing});
}

class HttpPetPackService implements PetPackService {
  HttpPetPackService({
    required String baseUrl,
    required String supabaseUrl,
    required String supabasePublishableKey,
    required AuthTokenProvider auth,
    http.Client? client,
    this.userId,
  }) : _baseUrl = baseUrl.replaceFirst(RegExp(r'/+$'), ''),
       _supabaseUrl = supabaseUrl.replaceFirst(RegExp(r'/+$'), ''),
       // ignore: prefer_initializing_formals
       _supabasePublishableKey = supabasePublishableKey,
       // Keep the public constructor arguments named without exposing the fields.
       // ignore: prefer_initializing_formals
       _auth = auth,
       // ignore: prefer_initializing_formals
       _client = client;

  /// Whose outfit to cache; null caches nothing.
  final String? userId;
  final String _baseUrl;
  final String _supabaseUrl;
  final String _supabasePublishableKey;
  final AuthTokenProvider _auth;
  final http.Client? _client;
  PetPackCatalog? _catalog;
  static final wardrobeChanges = ValueNotifier(0);
  // Shared by every instance: a screen opened mid-save must not read, or
  // change, the outfit from before that save.
  static final _pendingSaves = <String?, Future<void>>{};
  static final _pendingOutfitReads = <String, Future<List<PetItem>>>{};
  static final _revisions = <String?, int>{};

  int get _outfitRevision => _revisions[userId] ?? 0;
  Future<void>? get _pendingSave => _pendingSaves[userId];

  List<PetItem>? get _confirmedOutfit {
    final user = userId;
    return user == null ? null : PetOutfitCache.confirmed(user);
  }

  static HttpPetPackService? current() {
    if (!dotenv.isInitialized || !AppConfig.hasSupabase) {
      return null;
    }
    const debugUrl = kDebugMode
        ? String.fromEnvironment('NAVIPET_PACK_BACKEND_URL')
        : '';
    final baseUrl = debugUrl.isEmpty ? AppConfig.backendBaseUrl : debugUrl;
    if (Uri.tryParse(baseUrl)?.hasScheme != true) return null;
    final auth = Supabase.instance.client.auth;
    final session = auth.currentSession;
    if (session == null) return null;
    return HttpPetPackService(
      userId: session.user.id,
      baseUrl: baseUrl,
      supabaseUrl: AppConfig.supabaseUrl,
      supabasePublishableKey: AppConfig.supabasePublishableKey,
      auth: SupabaseAuthTokenProvider(auth, userId: session.user.id),
    );
  }

  static Map<PetItemCategory, String> _equipped(Map<String, dynamic> data) => {
    for (final row in data['equipped'] as List)
      PetItemCategory.values.byName(row['category'] as String):
          row['outfit_id'] as String,
  };

  @override
  Future<PetPackState> load() async {
    while (_pendingSave != null) {
      await _pendingSave;
    }
    final revision = _outfitRevision;
    final catalogFuture = loadCatalog();
    final data = await _request('GET', '/pet/packs');
    final catalog = await catalogFuture;
    final equipped = _equipped(data);
    final items = await _resolveOutfit(catalog, equipped.values);
    while (_pendingSave != null) {
      await _pendingSave;
    }
    if (revision == _outfitRevision) {
      _remember(items, equipped.length);
    } else {
      final saved = _confirmedOutfit;
      if (saved == null) return load();
      equipped
        ..clear()
        ..addEntries(saved.map((item) => MapEntry(item.category, item.id)));
    }
    // A worn item the catalog could not list must still be shown and removable.
    final unlisted = items.where((item) => catalog.findItem(item.id) == null);
    return PetPackState(
      data['balance'] as int,
      data['unopened'] as int,
      (data['owned'] as List).cast<String>().toSet(),
      equipped,
      catalog: unlisted.isEmpty
          ? catalog
          : PetPackCatalog([...catalog.items, ...unlisted], catalog.tiers),
      packPrices: switch (data['packPrices']) {
        {'1': final int one, '5': final int five, '10': final int ten}
            when one > 0 && five > 0 && ten > 0 =>
          {1: one, 5: five, 10: ten},
        _ => const {1: 20, 5: 100, 10: 200},
      },
    );
  }

  Future<PetPackCatalog> loadCatalog() async {
    try {
      return _catalog = PetPackCatalog.fromJson(
        await _request('GET', '/pet/packs/catalog'),
      );
    } on PackProblem {
      // Older backends may not have this route.
    } on http.ClientException {
      // The catalog is optional when the connection fails.
    } on TypeError {
      // A malformed response cannot replace the bundled catalog.
    } on ArgumentError {
      // An unrecognized category or tier cannot replace the bundled catalog.
    }
    return _catalog ?? const PetPackCatalog.bundled();
  }

  Future<List<PetItem>> loadOutfit() {
    final user = userId;
    if (user == null) return _loadOutfit();
    return _pendingOutfitReads[user] ??= _loadOutfit().whenComplete(() {
      _pendingOutfitReads.remove(user);
    });
  }

  Future<List<PetItem>> _loadOutfit() async {
    while (_pendingSave != null) {
      await _pendingSave;
    }
    final revision = _outfitRevision;
    final data = await _request('GET', '/pet/wardrobe');
    final ids = _equipped(data).values;
    var catalog = _catalog ?? const PetPackCatalog.bundled();
    if (revision == _outfitRevision &&
        ids.any((id) => catalog.findItem(id) == null)) {
      catalog = await loadCatalog();
    }
    final items = await _resolveOutfit(catalog, ids);
    while (_pendingSave != null) {
      await _pendingSave;
    }
    if (revision != _outfitRevision) {
      return _confirmedOutfit ?? _loadOutfit();
    }
    _remember(items, ids.length);
    return items;
  }

  Future<List<PetItem>> _resolveOutfit(
    PetPackCatalog catalog,
    Iterable<String> ids,
  ) async {
    final items = catalog.equippedItems(ids).toList();
    final user = userId;
    if (user == null || items.length == ids.length) return items;
    final prior =
        PetOutfitCache.latest(user) ?? await PetOutfitCache.stored(user);
    final missing = ids.toSet()..removeAll(items.map((item) => item.id));
    return [...items, ...prior.where((item) => missing.contains(item.id))];
  }

  void _remember(List<PetItem> items, int equippedCount) {
    final user = userId;
    // Incomplete outfits must be retried on the next visit.
    if (user != null) {
      unawaited(
        PetOutfitCache.save(
          user,
          items,
          confirmed: items.length == equippedCount,
        ),
      );
      wardrobeChanges.value++;
    }
  }

  @override
  Future<PetPackState> buy(int quantity) async {
    final before = await load();
    final result = await _request(
      'POST',
      '/pet/packs/buy',
      body: {'quantity': quantity},
    );
    return PetPackState(
      result['balance'] as int,
      result['unopened'] as int,
      before.owned,
      before.equipped,
      catalog: before.catalog,
      packPrices: before.packPrices,
    );
  }

  @override
  Future<PackOpening> open(int count) async {
    if (count < 1 || count > 10) {
      throw const PackProblem('Open between 1 and 10 packs at a time.');
    }
    final result = await _request(
      'POST',
      '/rest/v1/rpc/open_pet_packs_v3',
      body: {'p_quantity': count},
      useSupabase: true,
    );
    if (result['status'] == 'insufficient') {
      throw const PackProblem(
        'Not enough unopened packs. Refresh to update your count.',
      );
    }
    const invalidResponse = PackProblem(
      'Could not read your pack results. Refresh to check your collection.',
    );
    if (result case {
      'status': 'ok',
      'rewards': final List rewards,
      'balance': final int balance,
      'unopened': final int unopened,
    } when rewards.length == count) {
      var catalog = _catalog;
      if (catalog == null ||
          rewards.any(
            (reward) =>
                reward is Map &&
                reward['item'] is String &&
                catalog?.findItem(reward['item'] as String) == null,
          )) {
        catalog = await loadCatalog();
      }
      return PackOpening(
        [
          for (final reward in rewards)
            if (reward case {
              'item': final String id,
              'rarity': final String rarity,
              'duplicate': final bool duplicate,
              'refund': final int refund,
            })
              PackReward(
                catalog.rewardItem(id, PetRarity.values.byName(rarity)),
                duplicate,
                refund,
              )
            else
              throw invalidResponse,
        ],
        balance,
        unopened,
        catalog: catalog,
      );
    }
    throw invalidResponse;
  }

  @override
  Future<void> equip(PetItem item, {required bool wearing}) async {
    final prior = _pendingSaves[userId];
    final save = () async {
      await prior;
      await _saveEquip(item, wearing);
    }();
    final settled = save.then((_) {}, onError: (_) {});
    _pendingSaves[userId] = settled;
    try {
      await save;
    } finally {
      if (_pendingSaves[userId] == settled) _pendingSaves.remove(userId);
    }
  }

  Future<void> _saveEquip(PetItem item, bool wearing) async {
    final user = userId;
    try {
      if (wearing) {
        await _request(
          'PUT',
          '/pet/wardrobe',
          body: {'itemId': item.id, 'category': item.category.name},
        );
      } else {
        await _request(
          'DELETE',
          '/pet/wardrobe/${item.category.name}/${item.id}',
        );
      }
    } catch (_) {
      // The server may have applied the change before the reply was lost.
      final cached = user == null ? null : PetOutfitCache.latest(user);
      if (cached != null) {
        unawaited(PetOutfitCache.save(user!, cached, confirmed: false));
      }
      _revisions[userId] = _outfitRevision + 1;
      rethrow;
    }
    Future<void>? persist;
    if (user != null) {
      final outfit =
          PetOutfitCache.latest(user) ?? await PetOutfitCache.stored(user);
      persist = PetOutfitCache.save(user, [
        ...outfit.where(
          (worn) =>
              worn.category != item.category ||
              (!wearing && worn.id != item.id),
        ),
        if (wearing) item,
      ], confirmed: _confirmedOutfit != null);
    }
    _revisions[userId] = _outfitRevision + 1;
    wardrobeChanges.value++;
    await persist;
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    bool useSupabase = false,
  }) async {
    final client = _client ?? http.Client();
    try {
      Future<http.Response> send({bool refresh = false}) async {
        final auth = _auth;
        final token = await auth.token(forceRefresh: refresh);
        if (token == null ||
            token.isEmpty ||
            (auth is SupabaseAuthTokenProvider && !auth.isCurrentUser)) {
          throw const PackProblem('Sign in to use pet packs.');
        }
        final baseUrl = useSupabase ? _supabaseUrl : _baseUrl;
        final request = http.Request(method, Uri.parse('$baseUrl$path'))
          ..headers.addAll({
            'Accept': 'application/json',
            'Authorization': 'Bearer $token',
            if (useSupabase) 'apikey': _supabasePublishableKey,
            if (body != null) 'Content-Type': 'application/json',
          });
        if (body != null) request.body = jsonEncode(body);
        return client
            .send(request)
            .then(http.Response.fromStream)
            .timeout(const Duration(seconds: 30));
      }

      var response = await send();
      if (response.statusCode == 401) response = await send(refresh: true);
      if (response.statusCode == 401) {
        throw const PackProblem('Sign in to use pet packs.');
      }
      if (response.statusCode == 204) return const {};
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode >= 200 && response.statusCode < 300) return data;
      if (useSupabase) {
        throw const PackProblem(
          'Could not open packs. Refresh to check your collection.',
        );
      }
      final error = data['error'];
      if (error is Map) {
        if (error['shortfall'] case final int shortfall) {
          throw PackProblem('You need $shortfall more gems.');
        }
        if (error['message'] case final String message) {
          throw PackProblem(message);
        }
      }
      throw const PackProblem(
        'Could not reach your collection. Refresh to try again.',
      );
    } on TimeoutException {
      throw const PackProblem(
        'The request timed out. Refresh your collection to check its status.',
      );
    } on FormatException {
      throw const PackProblem('The pet server returned an invalid response.');
    } finally {
      if (_client == null) client.close();
    }
  }
}

class PackProblem implements Exception {
  const PackProblem(this.message);
  final String message;
}
