// Stateless Supabase Auth gateway adapter. It creates no GoTrueClient, stores
// no session and uses no browser storage/broadcast or background refresh timer.
import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'account_access_repository.dart';
import 'session_owner.dart';

class SupabaseAuthPort implements AuthPort, AccountAccessRepository {
  SupabaseAuthPort({
    required Uri authOrigin,
    required http.Client client,
    String? publishableKey,
  }) : _origin = authOrigin,
       _client = client,
       _publishableKey = publishableKey {
    // AppConfig validates release HTTPS and the explicit local debug policy.
  }

  final Uri _origin;
  final http.Client _client;
  final String? _publishableKey;

  Future<Map<String, dynamic>> _request(
    String path, {
    String method = 'GET',
    String? accessToken,
    Map<String, String>? body,
  }) async {
    try {
      final elapsed = Stopwatch()..start();
      Duration remaining() => const Duration(seconds: 10) - elapsed.elapsed;
      final request = http.Request(method, _origin.resolve('/auth/v1$path'))
        ..followRedirects = false
        ..maxRedirects = 0;
      request.headers['content-type'] = 'application/json';
      if (_publishableKey != null) request.headers['apikey'] = _publishableKey;
      if (accessToken != null) {
        request.headers['authorization'] = 'Bearer $accessToken';
      }
      if (body != null) request.body = jsonEncode(body);
      final response = await _client.send(request).timeout(remaining());
      final bytes = <int>[];
      final chunks = StreamIterator(response.stream);
      try {
        while (await chunks.moveNext().timeout(remaining())) {
          final chunk = chunks.current;
          if (bytes.length + chunk.length > 64 * 1024) {
            throw const SessionCoordinationException();
          }
          bytes.addAll(chunk);
        }
      } finally {
        await chunks.cancel();
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw const SessionCoordinationException();
      }
      if (bytes.isEmpty) return {};
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, dynamic>) {
        throw const SessionCoordinationException();
      }
      return decoded;
    } catch (_) {
      // Provider responses, passwords and tokens must not enter error logs.
      throw const SessionCoordinationException();
    }
  }

  AuthPair _pair(Map<String, dynamic> data) {
    final access = data['access_token'];
    final refresh = data['refresh_token'];
    if (access is! String ||
        refresh is! String ||
        access.isEmpty ||
        refresh.isEmpty ||
        data['token_type'] != 'bearer') {
      throw const SessionCoordinationException();
    }
    return AuthPair(accessToken: access, refreshToken: refresh);
  }

  @override
  Future<AuthPair> signIn(String email, String password) async => _pair(
    await _request(
      '/token?grant_type=password',
      method: 'POST',
      body: {'email': email, 'password': password},
    ),
  );

  @override
  Future<AuthPair> refresh(OwnedSession session) async => _pair(
    await _request(
      '/token?grant_type=refresh_token',
      method: 'POST',
      body: {'refresh_token': session.pair.refreshToken},
    ),
  );

  @override
  Future<OwnedSession> validate(AuthPair pair) async {
    // Auth validates this exact token's signature, expiry and live session.
    // Decode claims only AFTER the same token succeeds at the trusted endpoint.
    // The opaque refresh token's matching provenance comes from the trusted
    // provider/backend reply; /user cannot authenticate that token or pair it.
    final user = await _request('/user', accessToken: pair.accessToken);
    try {
      final pieces = pair.accessToken.split('.');
      if (pieces.length != 3) throw const SessionCoordinationException();
      final decoded = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(pieces[1]))),
      );
      if (decoded is! Map<String, dynamic>) {
        throw const SessionCoordinationException();
      }
      final sub = decoded['sub'];
      final sessionId = decoded['session_id'];
      final exp = decoded['exp'];
      final uuid = RegExp(
        r'^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$',
        caseSensitive: false,
      );
      if (sub is! String ||
          sessionId is! String ||
          exp is! int ||
          !uuid.hasMatch(sub) ||
          !uuid.hasMatch(sessionId) ||
          sub != user['id'] ||
          decoded['aud'] != 'authenticated') {
        throw const SessionCoordinationException();
      }
      final expiresAt = DateTime.fromMillisecondsSinceEpoch(
        exp * 1000,
        isUtc: true,
      );
      if (!expiresAt.isAfter(DateTime.now())) {
        throw const SessionCoordinationException();
      }
      return OwnedSession(
        pair: pair,
        userId: sub,
        sessionId: sessionId,
        expiresAt: expiresAt,
      );
    } catch (_) {
      throw const SessionCoordinationException();
    }
  }

  @override
  Future<void> signOut(OwnedSession session) async {
    await _request(
      '/logout?scope=local',
      method: 'POST',
      accessToken: session.pair.accessToken,
    );
  }

  @override
  Future<void> requestActivationCode(String email) async {
    try {
      await _request(
        '/resend',
        method: 'POST',
        body: {'type': 'signup', 'email': email.trim().toLowerCase()},
      );
    } catch (_) {
      throw const AccountAccessException();
    }
  }

  @override
  Future<void> requestPasswordResetCode(String email) async {
    try {
      await _request(
        '/recover',
        method: 'POST',
        body: {'email': email.trim().toLowerCase()},
      );
    } catch (_) {
      throw const AccountAccessException();
    }
  }

  @override
  Future<bool> activateWithCode({
    required String email,
    required String code,
    required String newPassword,
  }) => _setPasswordFromCode(
    email: email,
    code: code,
    newPassword: newPassword,
    type: 'signup',
  );

  @override
  Future<bool> resetPasswordWithCode({
    required String email,
    required String code,
    required String newPassword,
  }) => _setPasswordFromCode(
    email: email,
    code: code,
    newPassword: newPassword,
    type: 'recovery',
  );

  Future<bool> _setPasswordFromCode({
    required String email,
    required String code,
    required String newPassword,
    required String type,
  }) async {
    AuthPair? pair;
    try {
      final verified = await _request(
        '/verify',
        method: 'POST',
        body: {
          'email': email.trim().toLowerCase(),
          'token': code,
          'type': type,
        },
      );
      pair = _pair(verified);
      final user = verified['user'];
      if (user is! Map<String, dynamic> ||
          user['email'] is! String ||
          (user['email'] as String).toLowerCase() !=
              email.trim().toLowerCase()) {
        throw const AccountAccessException();
      }
      await _request(
        '/user',
        method: 'PUT',
        accessToken: pair.accessToken,
        body: {'password': newPassword},
      );
    } catch (_) {
      if (pair != null) {
        await _revoke(pair, 'local');
      }
      throw const AccountAccessException();
    }
    return _revoke(pair, 'global');
  }

  @override
  Future<bool> changePassword({
    required String email,
    required String currentPassword,
    required String newPassword,
    String? authenticatorCode,
  }) async {
    AuthPair? pair;
    AuthPair? elevatedPair;
    var changed = false;
    try {
      pair = await signIn(email.trim().toLowerCase(), currentPassword);
      final user = await _request('/user', accessToken: pair.accessToken);
      if ((user['email'] as String?)?.toLowerCase() !=
          email.trim().toLowerCase()) {
        throw const AccountAccessException();
      }

      final factors = user['factors'];
      if (factors != null && factors is! List) {
        throw const AccountAccessException();
      }
      Map<String, dynamic>? verifiedTotp;
      for (final factor in (factors as List?) ?? const []) {
        if (factor is! Map<String, dynamic>) {
          throw const AccountAccessException();
        }
        if (factor['factor_type'] == 'totp' &&
            factor['status'] == 'verified') {
          if (verifiedTotp != null) {
            throw const AccountAccessException();
          }
          verifiedTotp = factor;
        }
      }

      var updateToken = pair.accessToken;
      if (verifiedTotp != null) {
        final factorId = verifiedTotp['id'];
        if (factorId is! String ||
            !RegExp(
              r'^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$',
              caseSensitive: false,
            ).hasMatch(factorId)) {
          throw const AccountAccessException();
        }
        if (authenticatorCode == null ||
            !RegExp(r'^\d{6}$').hasMatch(authenticatorCode)) {
          if (!await _revoke(pair, 'local')) {
            throw const AccountAccessException();
          }
          throw const AccountAccessTotpRequired();
        }
        final challenge = await _request(
          '/factors/$factorId/challenge',
          method: 'POST',
          accessToken: pair.accessToken,
        );
        final challengeId = challenge['id'];
        if (challengeId is! String ||
            !RegExp(
              r'^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$',
              caseSensitive: false,
            ).hasMatch(challengeId)) {
          throw const AccountAccessException();
        }
        elevatedPair = _pair(
          await _request(
            '/factors/$factorId/verify',
            method: 'POST',
            accessToken: pair.accessToken,
            body: {'challenge_id': challengeId, 'code': authenticatorCode},
          ),
        );
        updateToken = elevatedPair.accessToken;
      }

      try {
        await _request(
          '/user',
          method: 'PUT',
          accessToken: updateToken,
          body: {'password': newPassword},
        );
      } catch (_) {
        throw const AccountAccessChangeUncertain();
      }
      changed = true;
      return await _revoke(elevatedPair ?? pair, 'global');
    } on AccountAccessTotpRequired {
      rethrow;
    } on AccountAccessChangeUncertain {
      if (elevatedPair != null) {
        await _revoke(elevatedPair, 'local');
      } else if (pair != null) {
        await _revoke(pair, 'local');
      }
      rethrow;
    } catch (_) {
      if (!changed) {
        if (elevatedPair != null) {
          await _revoke(elevatedPair, 'local');
        } else if (pair != null) {
          await _revoke(pair, 'local');
        }
      }
      throw const AccountAccessException();
    }
  }

  Future<bool> _revoke(AuthPair pair, String scope) async {
    try {
      await _request(
        '/logout?scope=$scope',
        method: 'POST',
        accessToken: pair.accessToken,
      );
      return true;
    } catch (_) {
      return false;
    }
  }
}
