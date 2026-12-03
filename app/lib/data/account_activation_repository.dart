import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'profile_api.dart';

enum AccountAccessPurpose {
  activate('activate'),
  reset('reset');

  const AccountAccessPurpose(this.value);
  final String value;
}

abstract interface class AccountAccessRepository {
  Future<void> requestCode(String email, AccountAccessPurpose purpose);
  Future<void> complete({
    required String email,
    required AccountAccessPurpose purpose,
    required String code,
    required String newPassword,
  });
}

class AccountActivationApi implements AccountAccessRepository {
  AccountActivationApi({required Uri baseUrl, required http.Client client})
    : _baseUrl = baseUrl,
      _client = client;

  final Uri _baseUrl;
  final http.Client _client;

  @override
  Future<void> requestCode(String email, AccountAccessPurpose purpose) async {
    await _post('account-access/codes', {
      'email': email.trim(),
      'purpose': purpose.value,
    }, expectedStatus: 202);
  }

  @override
  Future<void> complete({
    required String email,
    required AccountAccessPurpose purpose,
    required String code,
    required String newPassword,
  }) async {
    await _post('account-access/complete', {
      'email': email.trim(),
      'purpose': purpose.value,
      'code': code,
      'newPassword': newPassword,
    }, expectedStatus: 200);
  }

  Future<void> _post(
    String path,
    Map<String, String> body, {
    required int expectedStatus,
  }) async {
    try {
      final request = http.Request('POST', _baseUrl.resolve(path))
        ..followRedirects = false
        ..headers.addAll({
          'Accept': 'application/json',
          'Content-Type': 'application/json',
        })
        ..body = jsonEncode(body);
      final response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != expectedStatus) {
        throw ApiException(switch (response.statusCode) {
          400 => ApiFailure.invalidInput,
          _ => ApiFailure.unavailable,
        });
      }
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map<String, dynamic> ||
          decoded['message'] is! String ||
          (decoded['message'] as String).isEmpty) {
        throw const FormatException('Invalid account-access response.');
      }
    } on FormatException {
      throw const ApiException(ApiFailure.invalidResponse);
    } on http.ClientException {
      throw const ApiException(ApiFailure.unavailable);
    } on SocketException {
      throw const ApiException(ApiFailure.unavailable);
    } on TimeoutException {
      throw const ApiException(ApiFailure.unavailable);
    }
  }
}
