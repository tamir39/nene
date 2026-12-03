import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nene_app/data/account_activation_repository.dart';
import 'package:nene_app/data/profile_api.dart';
import 'package:nene_app/nene_app.dart';
import 'package:nene_app/session_controller.dart';

import 'test_doubles.dart';

AccountActivationApi _api(Future<http.Response> Function(http.Request) send) =>
    AccountActivationApi(
      baseUrl: Uri.parse('https://api.example.test/api/v1/'),
      client: MockClient((request) {
        expect(request.followRedirects, isFalse);
        expect(request.headers['Authorization'], isNull);
        return send(request);
      }),
    );

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  test('only an explicit boolean true enables account access', () async {
    for (final (body, status, enabled) in [
      ('{"enabled":true}', 200, true),
      ('{"enabled":false}', 200, false),
      ('{"enabled":"true"}', 200, false),
      ('not json', 200, false),
      ('{"enabled":true}', 404, false),
      ('{"enabled":true}', 302, false),
    ]) {
      final api = _api((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/api/v1/account-access/status');
        return http.Response(body, status);
      });
      expect(await api.isEnabled(), enabled);
    }
  });

  test(
    'unavailable checks and rejected completions are safely mapped',
    () async {
      final offline = _api((_) async => throw http.ClientException('offline'));
      expect(await offline.isEnabled(), isFalse);
      final api = _api(
        (_) async => http.Response('{"message":"Rejected"}', 400),
      );
      await expectLater(
        api.complete(
          email: 'customer@example.test',
          purpose: AccountAccessPurpose.activate,
          code: '123456',
          newPassword: 'demo-password-long',
        ),
        throwsA(
          isA<ApiException>().having(
            (exception) => exception.failure,
            'failure',
            ApiFailure.invalidInput,
          ),
        ),
      );
    },
  );

  testWidgets('reset appears after a positive status and uses the fixed API', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final auth = FakeAuth();
    addTearDown(auth.events.close);
    final session = SessionController(auth: auth, profiles: FakeProfiles());
    final status = Completer<http.Response>();
    final posts = <(String, dynamic)>[];
    final api = _api((request) async {
      if (request.method == 'GET') return status.future;
      posts.add((request.url.path, jsonDecode(request.body)));
      return http.Response(
        '{"message":"OK"}',
        request.url.path.endsWith('/codes') ? 202 : 200,
      );
    });
    await tester.pumpWidget(
      NeneApp(controller: session, banking: FakeBanking(), accountAccess: api),
    );
    expect(find.text('Forgot password?'), findsNothing);
    expect(find.text('Activate account'), findsNothing);
    await tester.enterText(
      find.byType(TextFormField).first,
      'customer@example.test',
    );
    status.complete(http.Response('{"enabled":true}', 200));
    await tester.pumpAndSettle();
    expect(find.text('Activate account'), findsOneWidget);

    await _tap(tester, find.text('Forgot password?'));
    expect(find.byType(TextFormField), findsOneWidget);
    expect(
      tester.widget<TextFormField>(find.byType(TextFormField)).controller!.text,
      'customer@example.test',
    );
    await _tap(tester, find.text('Send email code'));
    expect(
      find.text('If your email is eligible, a six-digit code will be sent.'),
      findsOneWidget,
    );

    final fields = find.byType(TextFormField);
    final code = fields.at(0);
    final password = fields.at(1);
    await tester.enterText(code, '234567');
    await tester.pumpAndSettle();
    await _tap(
      tester,
      find.descendant(of: code, matching: find.byTooltip('Clear text')),
    );
    expect(tester.widget<TextFormField>(code).controller!.text, isEmpty);
    await tester.enterText(code, '123456');
    await tester.ensureVisible(password);
    await tester.enterText(password, 'demo-password-long');
    await _tap(tester, find.text('Save new password'));
    expect(find.text('Password saved'), findsOneWidget);
    expect(posts.map((post) => [post.$1, post.$2]), [
      [
        '/api/v1/account-access/codes',
        {'email': 'customer@example.test', 'purpose': 'reset'},
      ],
      [
        '/api/v1/account-access/complete',
        {
          'email': 'customer@example.test',
          'purpose': 'reset',
          'code': '123456',
          'newPassword': 'demo-password-long',
        },
      ],
    ]);
    expect(auth.signInCount, 0);
    await _tap(tester, find.text('Back to sign in'));
    expect(find.text('Welcome to Nene'), findsOneWidget);
    expect(
      tester
          .widget<TextFormField>(find.byType(TextFormField).first)
          .controller!
          .text,
      'customer@example.test',
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  for (final enabled in [false, true]) {
    testWidgets('officer provisioning uses the $enabled account access status', (
      tester,
    ) async {
      final auth = FakeAuth()
        ..userId = 'user-id'
        ..accessToken = 'test-token';
      addTearDown(auth.events.close);
      final session = SessionController(
        auth: auth,
        profiles: FakeProfiles()..fetch = (_) async => officerProfile,
      );
      final banking = FakeBanking();
      await tester.pumpWidget(
        NeneApp(
          controller: session,
          banking: banking,
          accountAccess: _api(
            (_) async =>
                http.Response('{"enabled":$enabled}', enabled ? 200 : 404),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Create customer'));
      final fields = find.byType(TextFormField);
      expect(fields, findsNWidgets(enabled ? 4 : 5));
      await tester.enterText(fields.at(0), 'New Customer');
      await tester.enterText(fields.at(1), 'new@example.test');
      if (!enabled) await tester.enterText(fields.at(4), 'demo-password-long');
      await _tap(tester, find.text('Review customer'));
      await _tap(tester, find.text('Confirm and create'));
      expect(banking.creationDrafts.single.toJson(), {
        'email': 'new@example.test',
        'displayName': 'New Customer',
        'phone': null,
        'address': null,
        if (!enabled) 'initialPassword': 'demo-password-long',
      });
      expect(
        find.text(
          enabled
              ? 'Customer created. Ask them to choose Activate account on the sign-in screen.'
              : 'Customer created. Share their sign-in details privately.',
        ),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
    });
  }
}
