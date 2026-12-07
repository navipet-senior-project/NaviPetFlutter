import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_config.dart';
import 'auth_token_provider.dart';
import 'pet_item_catalog.dart';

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
  }) : _baseUrl = baseUrl.replaceFirst(RegExp(r'/+$'), ''),
       _supabaseUrl = supabaseUrl.replaceFirst(RegExp(r'/+$'), ''),
       // ignore: prefer_initializing_formals
       _supabasePublishableKey = supabasePublishableKey,
       // Keep the public constructor arguments named without exposing the fields.
       // ignore: prefer_initializing_formals
       _auth = auth,
       // ignore: prefer_initializing_formals
       _client = client;

  final String _baseUrl;
  final String _supabaseUrl;
  final String _supabasePublishableKey;
  final AuthTokenProvider _auth;
  final http.Client? _client;
  PetPackCatalog? _catalog;
  static final wardrobeChanges = ValueNotifier(0);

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
    if (auth.currentSession == null) return null;
    return HttpPetPackService(
      baseUrl: baseUrl,
      supabaseUrl: AppConfig.supabaseUrl,
      supabasePublishableKey: AppConfig.supabasePublishableKey,
      auth: SupabaseAuthTokenProvider(auth),
    );
  }

  static Map<PetItemCategory, String> _equipped(Map<String, dynamic> data) => {
    for (final row in data['equipped'] as List)
      PetItemCategory.values.byName(row['category'] as String):
          row['outfit_id'] as String,
  };

  @override
  Future<PetPackState> load() async {
    final catalog = loadCatalog();
    final data = await _request('GET', '/pet/packs');
    return PetPackState(
      data['balance'] as int,
      data['unopened'] as int,
      (data['owned'] as List).cast<String>().toSet(),
      _equipped(data),
      catalog: await catalog,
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

  Future<Map<PetItemCategory, String>> loadEquipped() async =>
      _equipped(await _request('GET', '/pet/wardrobe'));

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
    wardrobeChanges.value++;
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
        final token = await _auth.token(forceRefresh: refresh);
        if (token == null || token.isEmpty) {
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
