import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nene_app/data/account_activation_repository.dart';
import 'package:nene_app/ui/account_activation_screen.dart';

class _FakeAccountAccessRepository implements AccountAccessRepository {
  String? requestedEmail;
  AccountAccessPurpose? requestedPurpose;
  String? completedCode;
  String? completedPassword;

  @override
  Future<void> requestCode(String email, AccountAccessPurpose purpose) async {
    requestedEmail = email;
    requestedPurpose = purpose;
  }

  @override
  Future<void> complete({
    required String email,
    required AccountAccessPurpose purpose,
    required String code,
    required String newPassword,
  }) async {
    completedCode = code;
    completedPassword = newPassword;
  }
}

void main() {
  testWidgets('activation verifies a code before setting a first password', (
    tester,
  ) async {
    final repository = _FakeAccountAccessRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: AccountActivationScreen(
          repository: repository,
          purpose: AccountAccessPurpose.activate,
        ),
      ),
    );

    await tester.enterText(
      find.byType(TextFormField).at(0),
      'customer@example.invalid',
    );
    await tester.tap(find.text('Send email code'));
    await tester.pumpAndSettle();
    expect(repository.requestedEmail, 'customer@example.invalid');
    expect(repository.requestedPurpose, AccountAccessPurpose.activate);
    expect(
      find.text(
        'If an eligible customer account matches that email, a six-digit code will be sent.',
      ),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextFormField).at(1), '123456');
    await tester.enterText(
      find.byType(TextFormField).at(2),
      'new-password-long',
    );
    final submit = find.widgetWithText(FilledButton, 'Save new password');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();

    expect(repository.completedCode, '123456');
    expect(repository.completedPassword, 'new-password-long');
    expect(find.text('Password saved. You can now sign in.'), findsOneWidget);
  });

  testWidgets('password recovery uses a generic code-request response', (
    tester,
  ) async {
    final repository = _FakeAccountAccessRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: AccountActivationScreen(
          repository: repository,
          purpose: AccountAccessPurpose.reset,
        ),
      ),
    );

    await tester.enterText(
      find.byType(TextFormField).at(0),
      'unknown@example.invalid',
    );
    await tester.tap(find.text('Send email code'));
    await tester.pumpAndSettle();

    expect(repository.requestedEmail, 'unknown@example.invalid');
    expect(repository.requestedPurpose, AccountAccessPurpose.reset);
    expect(
      find.text(
        'If an eligible customer account matches that email, a six-digit code will be sent.',
      ),
      findsOneWidget,
    );
  });
}
