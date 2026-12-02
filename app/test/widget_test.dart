import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nene_app/data/user_profile.dart';
import 'package:nene_app/nene_app.dart';
import 'package:nene_app/session_controller.dart';

import 'test_doubles.dart';

void main() {
  testWidgets('unconfigured build has no sign-in or fake banking controls', (
    tester,
  ) async {
    await tester.pumpWidget(const NeneApp());
    expect(find.text('Nene is unavailable'), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
  });

  testWidgets('sign-in validates inputs before contacting authentication', (
    tester,
  ) async {
    final auth = FakeAuth();
    final controller = SessionController(auth: auth, profiles: FakeProfiles());
    await tester.pumpWidget(
      NeneApp(controller: controller, banking: FakeBanking()),
    );
    await tester.ensureVisible(find.text('Sign in'));
    await tester.tap(find.text('Sign in'));
    await tester.pump();
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(find.text('Enter your password.'), findsOneWidget);
    expect(auth.signInCount, 0);
    await tester.pumpWidget(const SizedBox());
    await auth.events.close();
  });

  testWidgets('sign-in clears each credential independently', (tester) async {
    final auth = FakeAuth();
    final controller = SessionController(auth: auth, profiles: FakeProfiles());
    await tester.pumpWidget(
      NeneApp(controller: controller, banking: FakeBanking()),
    );
    final fields = find.byType(TextFormField);
    final email = fields.at(0);
    final password = fields.at(1);
    Finder clearWithin(Finder field) =>
        find.descendant(of: field, matching: find.byTooltip('Clear text'));

    expect(find.byTooltip('Clear text'), findsNothing);
    await tester.enterText(email, 'demo@example.test');
    await tester.enterText(password, 'test-password');
    await tester.pumpAndSettle();
    await tester.tap(clearWithin(email));
    await tester.pumpAndSettle();
    expect(tester.widget<TextFormField>(email).controller!.text, isEmpty);
    expect(
      tester.widget<TextFormField>(password).controller!.text,
      'test-password',
    );
    expect(find.byTooltip('Show password'), findsOneWidget);
    await tester.tap(clearWithin(password));
    await tester.pumpAndSettle();
    expect(tester.widget<TextFormField>(password).controller!.text, isEmpty);
    expect(find.byTooltip('Clear text'), findsNothing);
    expect(auth.signInCount, 0);
    await tester.pumpWidget(const SizedBox());
    await auth.events.close();
  });

  testWidgets('officer workspace remains open until sign-out is confirmed', (
    tester,
  ) async {
    final auth = FakeAuth();
    final profiles = FakeProfiles()
      ..fetch = (_) async => const UserProfile(
        id: 'user-id',
        email: 'officer@example.test',
        displayName: 'Demo Officer',
        role: AppRole.officer,
      );
    final controller = SessionController(auth: auth, profiles: profiles);
    await tester.pumpWidget(
      NeneApp(controller: controller, banking: FakeBanking()),
    );
    await tester.enterText(
      find.byType(TextFormField).at(0),
      'officer@example.test',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'test-password');
    await tester.ensureVisible(find.text('Sign in'));
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Officer workspace'), findsOneWidget);
    expect(find.text('Demo Officer'), findsOneWidget);
    expect(find.byTooltip('Sign out'), findsNothing);
    await openProfileSignOut(tester);
    expect(find.text('Sign out of Nene?'), findsOneWidget);
    expect(auth.signOutCount, 0);
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Demo Officer'), findsOneWidget);
    expect(auth.signOutCount, 0);

    await openProfileSignOut(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(auth.signOutCount, 0);

    await signOutFromProfile(tester);
    expect(auth.signOutCount, 1);
    expect(find.text('Welcome to Nene'), findsOneWidget);
    expect(find.text('Demo Officer'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await auth.events.close();
  });

  testWidgets('workspace header follows scrolling while tabs stay in place', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final auth = FakeAuth()
      ..userId = 'user-id'
      ..accessToken = 'test-token';
    final controller = SessionController(auth: auth, profiles: FakeProfiles());
    await tester.pumpWidget(
      NeneApp(controller: controller, banking: FakeBanking()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NavigationDestination, 'Profile'));
    await tester.pumpAndSettle();

    final header = find.ancestor(
      of: find.byType(AppBar),
      matching: find.byType(AnimatedAlign),
    );
    final tabBar = find.byType(NavigationBar);
    final tabsBefore = tester.getRect(tabBar);
    final scroll = find.byType(SingleChildScrollView);

    expect(tester.getSize(header).height, kToolbarHeight);
    await tester.drag(scroll, const Offset(0, -165));
    await tester.pumpAndSettle();
    expect(tester.getSize(header).height, 0);
    expect(tester.getRect(tabBar), tabsBefore);
    await tester.drag(scroll, const Offset(0, 135));
    await tester.pumpAndSettle();
    expect(tester.getSize(header).height, kToolbarHeight);
    expect(tester.getRect(tabBar), tabsBefore);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await auth.events.close();
  });

  testWidgets(
    'large text and keyboard keep sign-in reachable on a small phone',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      addTearDown(tester.view.resetViewInsets);
      final auth = FakeAuth()..signInError = StateError('Unavailable');
      final controller = SessionController(
        auth: auth,
        profiles: FakeProfiles(),
      );
      await tester.pumpWidget(
        NeneApp(controller: controller, banking: FakeBanking()),
      );
      await tester.enterText(
        find.byType(TextFormField).at(0),
        'demo@example.test',
      );
      await tester.enterText(find.byType(TextFormField).at(1), 'test-password');
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Sign in'));
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();
      expect(auth.signInCount, 1);
      final fields = tester.widgetList<TextFormField>(
        find.byType(TextFormField),
      );
      expect(fields.elementAt(0).controller!.text, 'demo@example.test');
      expect(fields.elementAt(1).controller!.text, 'test-password');
      expect(
        find.text('Unable to sign in. Check your details and connection.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await auth.events.close();
    },
  );

  testWidgets('customer profile remains truthful at large text size', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final auth = FakeAuth()
      ..userId = 'user-id'
      ..accessToken = 'test-token';
    final controller = SessionController(auth: auth, profiles: FakeProfiles());
    await tester.pumpWidget(
      NeneApp(controller: controller, banking: FakeBanking()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Demo Student'), findsOneWidget);
    // Customer-only navigation is shown; the officer workspace is not.
    expect(find.text('Profile'), findsOneWidget);
    expect(find.text('Officer workspace'), findsNothing);
    expect(find.text('Test funds only'), findsOneWidget);
    expect(find.text('Transfer'), findsNothing);
    expect(tester.takeException(), isNull);
    await signOutFromProfile(tester);
    expect(find.text('Demo Student'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await auth.events.close();
  });
}
