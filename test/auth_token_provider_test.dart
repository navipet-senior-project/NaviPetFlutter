import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:navipet/data/auth_token_provider.dart';
import 'package:navipet/data/pet_pack_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A `GoTrueClient` stand-in for tests. It never talks to Supabase: instead
/// of relying on the real client's internal behavior (e.g. whether a missing
/// session is detected before or after a network round-trip — an
/// undocumented implementation detail that could change between `gotrue`
/// versions), it overrides the two members `SupabaseAuthTokenProvider`
/// touches and lets the test fully control them.
class FakeGoTrueClient extends GoTrueClient {
  FakeGoTrueClient() : super(autoRefreshToken: false);

  Session? session;
  void Function()? onSessionRead;
  Object? refreshError;
  int refreshCalls = 0;

  @override
  Session? get currentSession {
    onSessionRead?.call();
    return session;
  }

  @override
  Future<AuthResponse> refreshSession([String? refreshToken]) async {
    refreshCalls++;
    final error = refreshError;
    if (error != null) throw error;
    return AuthResponse(session: session);
  }
}

Session _sessionWith(String accessToken, {String userId = 'user-1'}) => Session(
  accessToken: accessToken,
  tokenType: 'bearer',
  user: User(
    id: userId,
    appMetadata: {},
    userMetadata: {},
    aud: 'authenticated',
    createdAt: '2024-01-01T00:00:00Z',
  ),
);

void main() {
  test('Outfit requests stop if the session changes before dispatch', () async {
    final auth = FakeGoTrueClient()..session = _sessionWith('token-a');
    addTearDown(auth.dispose);
    auth.onSessionRead = () {
      auth.onSessionRead = null;
      scheduleMicrotask(() => auth.session = null);
    };
    var sends = 0;
    final client = MockClient((request) async {
      sends++;
      return http.Response('{}', 409);
    });
    addTearDown(client.close);
    final service = HttpPetPackService(
      baseUrl: 'https://backend.example',
      supabaseUrl: 'https://database.example',
      supabasePublishableKey: 'test-key',
      auth: SupabaseAuthTokenProvider(auth, userId: 'user-1'),
      userId: 'user-1',
      client: client,
    );
    await expectLater(service.loadOutfit(), throwsA(isA<PackProblem>()));
    expect(sends, 0);
  });

  test(
    'A bound token provider stops after an account switch or sign-out',
    () async {
      final auth = FakeGoTrueClient()..session = _sessionWith('token-a');
      addTearDown(auth.dispose);
      final provider = SupabaseAuthTokenProvider(auth, userId: 'user-1');
      expect(await provider.token(), 'token-a');

      auth.session = _sessionWith('token-b', userId: 'user-2');
      expect(await provider.token(forceRefresh: true), isNull);
      expect(auth.refreshCalls, 0);

      auth.session = null;
      expect(await provider.token(), isNull);
    },
  );

  test('returns null when no Supabase session exists', () async {
    final auth = FakeGoTrueClient();
    addTearDown(auth.dispose);
    final provider = SupabaseAuthTokenProvider(auth);

    expect(await provider.token(), isNull);
  });

  test('returns the current access token without forcing a refresh', () async {
    final auth = FakeGoTrueClient()..session = _sessionWith('token-a');
    addTearDown(auth.dispose);
    final provider = SupabaseAuthTokenProvider(auth);

    expect(await provider.token(), 'token-a');
    expect(auth.refreshCalls, 0);
  });

  test(
    'refreshes the session before returning the token when forced',
    () async {
      final auth = FakeGoTrueClient()..session = _sessionWith('token-a');
      addTearDown(auth.dispose);
      final provider = SupabaseAuthTokenProvider(auth);

      expect(await provider.token(forceRefresh: true), 'token-a');
      expect(auth.refreshCalls, 1);
    },
  );

  test('swallows a failed forced refresh instead of throwing', () async {
    final auth = FakeGoTrueClient()..refreshError = Exception('refresh failed');
    addTearDown(auth.dispose);
    final provider = SupabaseAuthTokenProvider(auth);

    expect(await provider.token(forceRefresh: true), isNull);
    expect(auth.refreshCalls, 1);
  });
}
