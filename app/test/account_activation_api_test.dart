import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nene_app/data/account_activation_repository.dart';
import 'package:nene_app/data/profile_api.dart';

void main() {
  const baseUrl = 'https://api.example.test/api/v1/';

  test(
    'requests email code without exposing whether the account exists',
    () async {
      final client = MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/api/v1/account-access/codes');
        expect(request.followRedirects, isFalse);
        expect(jsonDecode(request.body), {
          'email': 'customer@example.test',
          'purpose': 'activate',
        });
        return http.Response(
          jsonEncode({
            'message':
                'If an eligible customer account matches that email, a six-digit code will be sent.',
          }),
          202,
        );
      });
      final api = AccountActivationApi(
        baseUrl: Uri.parse(baseUrl),
        client: client,
      );

      await api.requestCode(
        'customer@example.test',
        AccountAccessPurpose.activate,
      );
    },
  );

  test(
    'completes reset with exactly the entered code and new password',
    () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/api/v1/account-access/complete');
        expect(jsonDecode(request.body), {
          'email': 'customer@example.test',
          'purpose': 'reset',
          'code': '012345',
          'newPassword': 'new-password-long',
        });
        return http.Response(
          jsonEncode({'message': 'Password saved. You can now sign in.'}),
          200,
        );
      });
      final api = AccountActivationApi(
        baseUrl: Uri.parse(baseUrl),
        client: client,
      );

      await api.complete(
        email: 'customer@example.test',
        purpose: AccountAccessPurpose.reset,
        code: '012345',
        newPassword: 'new-password-long',
      );
    },
  );

  test('maps invalid/expired code errors to a safe client failure', () async {
    final client = MockClient(
      (_) async => http.Response('{"message":"Invalid code"}', 400),
    );
    final api = AccountActivationApi(
      baseUrl: Uri.parse(baseUrl),
      client: client,
    );

    await expectLater(
      api.complete(
        email: 'customer@example.test',
        purpose: AccountAccessPurpose.activate,
        code: '000000',
        newPassword: 'new-password-long',
      ),
      throwsA(
        isA<ApiException>().having(
          (error) => error.failure,
          'failure',
          ApiFailure.invalidInput,
        ),
      ),
    );
  });
}
