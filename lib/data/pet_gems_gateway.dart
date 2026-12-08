import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'auth_token_provider.dart';
import 'pet_item_catalog.dart';

class PetScreenData {
  const PetScreenData({
    required this.nextResetAt,
    this.dailyLoginEarned,
    this.balance,
    this.equippedIds,
    this.catalog,
    this.hasErrors = false,
  });

  final DateTime nextResetAt;
  final int? dailyLoginEarned;
  final int? balance;
  final List<String>? equippedIds;
  final PetPackCatalog? catalog;
  final bool hasErrors;

  bool get isComplete =>
      !hasErrors &&
      dailyLoginEarned != null &&
      balance != null &&
      equippedIds != null &&
      catalog != null;
}

class PetWallet {
  const PetWallet(this.balance, this.equippedOutfit, this.ownedOutfits);
  final int balance;
  final String? equippedOutfit;
  final Set<String> ownedOutfits;

  factory PetWallet.fromJson(Map<String, dynamic> json) => PetWallet(
    (json['balance'] as num).toInt(),
    json['equippedOutfit'] as String?,
    (json['ownedOutfits'] as List).cast<String>().toSet(),
  );
}

class PetGemsException implements Exception {
  const PetGemsException(this.message, this.statusCode, {this.shortfall});
  final String message;
  final int statusCode;
  final int? shortfall;
  @override
  String toString() =>
      shortfall == null ? message : '$message ($shortfall more gems needed)';
}

abstract interface class PetGemsGateway {
  Future<PetWallet> getGems();
  Future<PetScreenData> openPetScreen(String userId);
  Future<PetWallet> buy(String outfitId, {bool equip = false});
  Future<PetWallet> equip(String outfitId);
  Future<String> startNavigation(
    String destinationId,
    double latitude,
    double longitude,
  );
  Future<int> finishNavigation(
    String tripId,
    double latitude,
    double longitude,
  );
}

class HttpPetGemsGateway implements PetGemsGateway {
  HttpPetGemsGateway({
    required String baseUrl,
    required AuthTokenProvider auth,
    http.Client? client,
  }) : _baseUrl = baseUrl.replaceFirst(RegExp(r'/+$'), ''),
       // ignore: prefer_initializing_formals
       _auth = auth,
       _client = client ?? http.Client();

  final String _baseUrl;
  final AuthTokenProvider _auth;
  final http.Client _client;

  @override
  Future<PetWallet> getGems() =>
      _request('GET', '/pet/gems', PetWallet.fromJson);

  @override
  Future<PetScreenData> openPetScreen(String userId) => _request(
    'POST',
    '/graphql/pet-screen',
    (envelope) {
      final data = (envelope['data'] as Map)['openPetScreen'] as Map;
      final catalog = data['catalog'] as Map?;
      final wardrobe = data['wardrobe'] as List?;
      return PetScreenData(
        nextResetAt: DateTime.parse(data['nextResetAt'] as String),
        dailyLoginEarned: data['dailyLoginEarned'] as int?,
        balance: (data['wallet'] as Map?)?['balance'] as int?,
        equippedIds: wardrobe?.map((row) => row['itemId'] as String).toList(),
        catalog: catalog == null
            ? null
            : PetPackCatalog.fromItemsJson(catalog['items'] as List),
        hasErrors: (envelope['errors'] as List?)?.isNotEmpty ?? false,
      );
    },
    userId: userId,
    body: const {
      'query': '''
        mutation {
          openPetScreen {
            dailyLoginEarned
            nextResetAt
            wallet { balance }
            wardrobe { itemId }
            catalog { items { itemId name category rarity imageUrl } }
          }
        }
      ''',
    },
  );

  @override
  Future<PetWallet> buy(String outfitId, {bool equip = false}) async {
    return _request(
      'POST',
      '/pet/costumes/buy',
      _balanceOnly,
      body: {'outfitId': outfitId, 'equip': equip},
    );
  }

  @override
  Future<PetWallet> equip(String outfitId) async {
    return _request(
      'POST',
      '/pet/costumes/equip',
      _balanceOnly,
      body: {'outfitId': outfitId},
    );
  }

  @override
  Future<String> startNavigation(
    String destinationId,
    double latitude,
    double longitude,
  ) async {
    return _request(
      'POST',
      '/pet/rewards/navigation/start',
      (data) => data['tripId'] as String,
      body: {
        'destinationId': destinationId,
        'latitude': latitude,
        'longitude': longitude,
      },
    );
  }

  @override
  Future<int> finishNavigation(
    String tripId,
    double latitude,
    double longitude,
  ) async {
    return _request(
      'POST',
      '/pet/rewards/navigation/finish',
      (data) => (data['earned'] as num).toInt(),
      body: {'tripId': tripId, 'latitude': latitude, 'longitude': longitude},
    );
  }

  // buy/equip answer with the balance and equipped outfit only.
  static PetWallet _balanceOnly(Map<String, dynamic> data) => PetWallet(
    (data['balance'] as num).toInt(),
    data['equippedOutfit'] as String?,
    const {},
  );

  Future<T> _request<T>(
    String method,
    String path,
    T Function(Map<String, dynamic> data) parse, {
    Map<String, dynamic>? body,
    String? userId,
  }) async {
    final provider = _auth;
    final auth = userId != null && provider is SupabaseAuthTokenProvider
        ? provider.forUser(userId)
        : provider;
    Future<http.Response> send(bool refresh) async {
      final token = await auth.token(forceRefresh: refresh);
      if (token == null ||
          token.isEmpty ||
          (auth is SupabaseAuthTokenProvider && !auth.isCurrentUser)) {
        throw const PetGemsException('Sign in to use pet gems.', 401);
      }
      final request = http.Request(method, Uri.parse('$_baseUrl$path'))
        ..headers.addAll({
          'Accept': 'application/json',
          'Authorization': 'Bearer $token',
          if (body != null) 'Content-Type': 'application/json',
        });
      if (body != null) request.body = jsonEncode(body);
      try {
        return await _client
            .send(request)
            .then(http.Response.fromStream)
            .timeout(const Duration(seconds: 30));
      } on TimeoutException {
        throw const PetGemsException(
          'The pet server timed out. Try again.',
          408,
        );
      } on http.ClientException {
        throw const PetGemsException('Could not reach the pet server.', 0);
      }
    }

    var response = await send(false);
    if (response.statusCode == 401) response = await send(true);
    Map<String, dynamic> data;
    try {
      data = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw PetGemsException(
        'The pet server returned an invalid response.',
        response.statusCode,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final error = data['error'];
      final details = error is Map ? error['details'] : null;
      final shortfall = error is Map
          ? error['shortfall'] ?? (details is Map ? details['shortfall'] : null)
          : null;
      throw PetGemsException(
        error is Map && error['message'] is String
            ? error['message'] as String
            : 'Pet request failed.',
        response.statusCode,
        shortfall: shortfall is num ? shortfall.toInt() : null,
      );
    }
    try {
      return parse(data);
    } catch (_) {
      throw PetGemsException(
        'The pet server returned an invalid response.',
        response.statusCode,
      );
    }
  }
}
