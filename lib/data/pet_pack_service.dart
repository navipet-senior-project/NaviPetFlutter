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
  const PetPackState(this.balance, this.unopened, this.owned, this.equipped);

  final int balance;
  final int unopened;
  final Set<String> owned;
  final Map<PetItemCategory, String> equipped;
}

class PackReward {
  const PackReward(this.item, this.duplicate, this.unopened);

  final PetItem item;
  final bool duplicate;
  final int unopened;
}

abstract interface class PetPackService {
  Future<PetPackState> load();
  Future<PetPackState> buy(int quantity);
  Future<PackReward> open();
  Future<void> equip(PetItem item, {required bool wearing});
}

class HttpPetPackService implements PetPackService {
  HttpPetPackService({
    required String baseUrl,
    required AuthTokenProvider auth,
    http.Client? client,
  }) : _baseUrl = baseUrl.replaceFirst(RegExp(r'/+$'), ''),
       // Keep the public constructor arguments named without exposing the fields.
       // ignore: prefer_initializing_formals
       _auth = auth,
       // ignore: prefer_initializing_formals
       _client = client;

  final String _baseUrl;
  final AuthTokenProvider _auth;
  final http.Client? _client;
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
    final data = await _request('GET', '/pet/packs');
    return PetPackState(
      data['balance'] as int,
      data['unopened'] as int,
      (data['owned'] as List).cast<String>().toSet(),
      _equipped(data),
    );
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
    );
  }

  @override
  Future<PackReward> open() async {
    final result = await _request(
      'POST',
      '/pet/packs/open',
      body: {'catalogVersion': 2},
    );
    return PackReward(
      petItemCatalog.firstWhere((item) => item.id == result['item']),
      result['duplicate'] as bool,
      result['unopened'] as int,
    );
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
  }) async {
    final client = _client ?? http.Client();
    try {
      Future<http.Response> send({bool refresh = false}) async {
        final token = await _auth.token(forceRefresh: refresh);
        if (token == null || token.isEmpty) {
          throw const PackProblem('Sign in to use pet packs.');
        }
        final request = http.Request(method, Uri.parse('$_baseUrl$path'))
          ..headers.addAll({
            'Accept': 'application/json',
            'Authorization': 'Bearer $token',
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
