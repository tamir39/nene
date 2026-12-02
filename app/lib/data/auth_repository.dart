import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:async';
import 'session_owner.dart';

/// App entry point uses this owner; the legacy adapter is retained for SDK
/// regression fixtures only and is never constructed by main.
class OwnedAuthRepository implements AuthRepository, ForegroundAuth {
  OwnedAuthRepository(this.owner, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now {
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (_foreground) unawaited(_refreshIfNeeded());
    });
  }
  final SessionOwner owner;
  final DateTime Function() _clock;
  late final Timer _timer;
  bool _foreground = true;
  Future<bool>? _refreshing;

  @override
  void pause() => _foreground = false;

  @override
  Future<bool> resume() {
    _foreground = true;
    return _refreshIfNeeded();
  }

  Future<bool> _refreshIfNeeded() {
    final pending = _refreshing;
    if (pending != null) return pending;
    final session = owner.session;
    if (session == null ||
        session.expiresAt.difference(_clock()) >= const Duration(minutes: 3)) {
      return Future.value(false);
    }
    return _refreshing = owner
        .refresh()
        .then((_) => true, onError: (Object _) => true)
        .whenComplete(() => _refreshing = null);
  }

  @override
  String? get userId => owner.session?.userId;
  @override
  String? get accessToken => owner.session?.pair.accessToken;
  @override
  Stream<void> get changes => owner.changes;
  @override
  Future<void> signIn(String email, String password) =>
      owner.signIn(email, password);
  @override
  Future<void> signOut() => owner.signOut();
  void dispose() {
    _timer.cancel();
    owner.dispose();
  }
}

abstract interface class AuthRepository {
  String? get userId;
  String? get accessToken;
  Stream<void> get changes;
  Future<void> signIn(String email, String password);
  Future<void> signOut();
}

/// Pause periodic refresh while Android can suspend networking.
abstract interface class ForegroundAuth {
  void pause();

  /// Returns whether Auth refresh was attempted instead of using the old token.
  Future<bool> resume();
}

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client);
  final SupabaseClient _client;

  @override
  String? get userId => _client.auth.currentUser?.id;

  @override
  String? get accessToken => _client.auth.currentSession?.accessToken;

  @override
  Stream<void> get changes => _client.auth.onAuthStateChange.map((_) {});

  @override
  Future<void> signIn(String email, String password) async {
    await _client.auth.signInWithPassword(email: email, password: password);
  }

  @override
  Future<void> signOut() => _client.auth
      .signOut(scope: SignOutScope.local)
      .timeout(const Duration(seconds: 15));
}
