import 'package:supabase_flutter/supabase_flutter.dart';

/// Supplies the Supabase access token that the campus API requires.
abstract interface class AuthTokenProvider {
  /// Returns the current access token, or `null` when no session exists.
  ///
  /// [forceRefresh] asks the backing session to rotate before returning, which
  /// the gateways use exactly once after a 401.
  Future<String?> token({bool forceRefresh = false});
}

/// A no-session stand-in for callers that require a non-null
/// [AuthTokenProvider] (e.g. `HttpRecentSearchesGateway`, whose gateway
/// requires one) when Supabase itself is not configured. Requests go out
/// unauthenticated rather than the app failing to build its dependencies.
class AnonymousAuthTokenProvider implements AuthTokenProvider {
  @override
  Future<String?> token({bool forceRefresh = false}) async => null;
}

class SupabaseAuthTokenProvider implements AuthTokenProvider {
  SupabaseAuthTokenProvider(this._auth, {this.userId});

  final GoTrueClient _auth;
  final String? userId;

  SupabaseAuthTokenProvider forUser(String userId) =>
      SupabaseAuthTokenProvider(_auth, userId: userId);

  bool get isCurrentUser =>
      userId == null || _auth.currentSession?.user.id == userId;

  @override
  Future<String?> token({bool forceRefresh = false}) async {
    if (!isCurrentUser) return null;
    if (forceRefresh) {
      try {
        await _auth.refreshSession();
      } on Object {
        // A failed refresh leaves the stale token in place; the caller turns
        // the resulting second 401 into a sign-in prompt.
      }
    }
    final session = _auth.currentSession;
    return userId == null || session?.user.id == userId
        ? session?.accessToken
        : null;
  }
}
