import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'package:nene_app/data/account_access_repository.dart';
import 'package:nene_app/data/supabase_auth_port.dart';

const email = 'customer@example.invalid';
const factorId = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const challengeId = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const authOrigin = 'http://127.0.0.1:54321';

class _ControlledClient extends http.BaseClient {
  _ControlledClient(this.respond);

  final Future<http.StreamedResponse> Function(http.Request) respond;
  final requests = <http.Request>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final typed = request as http.Request;
    requests.add(typed);
    return respond(typed);
  }
}

http.StreamedResponse _response(Object? body, {int status = 200}) =>
    http.StreamedResponse(
      Stream.value(body == null ? <int>[] : utf8.encode(jsonEncode(body))),
      status,
      headers: const {'content-type': 'application/json'},
    );

Map<String, dynamic> _grant(String suffix) => {
  'access_token': 'access-$suffix',
  'refresh_token': 'refresh-$suffix',
  'token_type': 'bearer',
};

Map<String, dynamic> _user({List<Map<String, dynamic>> factors = const []}) => {
  'id': 'user-id',
  'email': email,
  'factors': factors,
};

void main() {
  test(
    'activation and recovery use distinct Supabase Auth code types',
    () async {
      final client = _ControlledClient((request) async {
        if (request.url.path.endsWith('/resend')) return _response({});
        if (request.url.path.endsWith('/recover')) return _response({});
        if (request.url.path.endsWith('/verify')) {
          return _response({..._grant('verified'), 'user': _user()});
        }
        if (request.url.path.endsWith('/user') && request.method == 'PUT') {
          return _response({});
        }
        if (request.url.path.endsWith('/logout')) return _response(null);
        return _response({}, status: 404);
      });
      final repository = SupabaseAuthPort(
        authOrigin: Uri.parse(authOrigin),
        client: client,
      );

      await repository.requestActivationCode(email);
      await repository.requestPasswordResetCode(email);
      expect(
        await repository.activateWithCode(
          email: email,
          code: '123456',
          newPassword: 'a-new-password-long-enough',
        ),
        isTrue,
      );
      expect(
        await repository.resetPasswordWithCode(
          email: email,
          code: '654321',
          newPassword: 'another-new-password-long',
        ),
        isTrue,
      );

      final requests = client.requests;
      expect(jsonDecode(requests[0].body), {'type': 'signup', 'email': email});
      expect(jsonDecode(requests[1].body), {'email': email});
      expect(jsonDecode(requests[2].body), {
        'email': email,
        'token': '123456',
        'type': 'signup',
      });
      expect(jsonDecode(requests[5].body), {
        'email': email,
        'token': '654321',
        'type': 'recovery',
      });
      expect(
        requests
            .where((request) => request.url.path.endsWith('/logout'))
            .length,
        2,
      );
    },
  );

  test('password change requires a fresh verified TOTP challenge', () async {
    final client = _ControlledClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/token')) return _response(_grant('password'));
      if (path.endsWith('/user') && request.method == 'GET') {
        return _response(
          _user(
            factors: [
              {'id': factorId, 'factor_type': 'totp', 'status': 'verified'},
            ],
          ),
        );
      }
      if (path.endsWith('/challenge')) return _response({'id': challengeId});
      if (path.endsWith('/verify')) return _response(_grant('aal2'));
      if (path.endsWith('/user') && request.method == 'PUT') {
        return _response({});
      }
      if (path.endsWith('/logout')) return _response(null);
      return _response({}, status: 404);
    });
    final repository = SupabaseAuthPort(
      authOrigin: Uri.parse(authOrigin),
      client: client,
    );

    expect(
      await repository.changePassword(
        email: email,
        currentPassword: 'current-password',
        newPassword: 'new-password-long-enough',
        authenticatorCode: '123456',
      ),
      isTrue,
    );

    expect(client.requests.map((request) => request.url.path), [
      '/auth/v1/token',
      '/auth/v1/user',
      '/auth/v1/factors/$factorId/challenge',
      '/auth/v1/factors/$factorId/verify',
      '/auth/v1/user',
      '/auth/v1/logout',
    ]);
    expect(jsonDecode(client.requests[3].body), {
      'challenge_id': challengeId,
      'code': '123456',
    });
    expect(jsonDecode(client.requests[4].body), {
      'password': 'new-password-long-enough',
    });
    expect(client.requests.last.url.queryParameters['scope'], 'global');
  });

  test(
    'password change requests TOTP instead of updating without its code',
    () async {
      final client = _ControlledClient((request) async {
        if (request.url.path.endsWith('/token')) {
          return _response(_grant('password'));
        }
        if (request.url.path.endsWith('/user')) {
          return _response(
            _user(
              factors: [
                {'id': factorId, 'factor_type': 'totp', 'status': 'verified'},
              ],
            ),
          );
        }
        if (request.url.path.endsWith('/logout')) return _response(null);
        return _response({}, status: 404);
      });
      final repository = SupabaseAuthPort(
        authOrigin: Uri.parse(authOrigin),
        client: client,
      );

      await expectLater(
        repository.changePassword(
          email: email,
          currentPassword: 'current-password',
          newPassword: 'new-password-long-enough',
        ),
        throwsA(isA<AccountAccessTotpRequired>()),
      );
      expect(
        client.requests.any((request) => request.method == 'PUT'),
        isFalse,
      );
      expect(client.requests.last.url.queryParameters['scope'], 'local');
    },
  );

  test(
    'an uncertain password update is not reported as an invalid code',
    () async {
      final client = _ControlledClient((request) async {
        final path = request.url.path;
        if (path.endsWith('/token')) return _response(_grant('password'));
        if (path.endsWith('/user') && request.method == 'GET') {
          return _response(_user());
        }
        if (path.endsWith('/user') && request.method == 'PUT') {
          throw http.ClientException('synthetic timeout');
        }
        if (path.endsWith('/logout')) return _response(null);
        return _response({}, status: 404);
      });
      final repository = SupabaseAuthPort(
        authOrigin: Uri.parse(authOrigin),
        client: client,
      );

      await expectLater(
        repository.changePassword(
          email: email,
          currentPassword: 'current-password',
          newPassword: 'new-password-long-enough',
        ),
        throwsA(isA<AccountAccessChangeUncertain>()),
      );
      expect(client.requests.last.url.path, '/auth/v1/logout');
    },
  );
}
