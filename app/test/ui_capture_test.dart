// Renders review/report screenshots of the main workspace screens with the
// bundled Be Vietnam Pro font. Skipped in ordinary runs; generate with:
//   flutter test test/ui_capture_test.dart --dart-define=CAPTURE_UI=true
// Images are written to the ignored ../.tmp/ui-review/ folder.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nene_app/data/account_history_api.dart';
import 'package:nene_app/data/assistant_api.dart';
import 'package:nene_app/data/banking_repository.dart';
import 'package:nene_app/data/branches_api.dart';
import 'package:nene_app/data/savings_policy_api.dart';
import 'package:nene_app/data/security_api.dart';
import 'package:nene_app/data/session_owner.dart';
import 'package:nene_app/data/user_profile.dart';
import 'package:nene_app/nene_app.dart';
import 'package:nene_app/session_controller.dart';
import 'package:nene_app/ui/nene_components.dart';
import 'package:nene_app/ui/payments_screen.dart';

import 'security_screen_test.dart' show Port;
import 'test_doubles.dart';

const _capture = bool.fromEnvironment('CAPTURE_UI');
final _base = Uri.parse('http://localhost/api/v1/');
final _offline = MockClient((_) async => http.Response('{}', 404));
const _key = ValueKey('ui-capture');

const _an = UserProfile(
  id: 'user-id',
  email: 'an@example.invalid',
  displayName: 'Nguyễn Văn An',
  role: AppRole.customer,
  phone: '+84 901 000 001',
  address: 'Quận 7, TP. Hồ Chí Minh',
);
const _officer = UserProfile(
  id: 'officer-id',
  email: 'officer@example.invalid',
  displayName: 'Nene Officer',
  role: AppRole.officer,
);
const _accounts = [
  BankAccount(
    id: 'checking',
    accountNumber: '100000000001',
    type: 'checking',
    currency: 'VND',
    balanceMinor: '3000000',
    status: 'active',
  ),
  BankAccount(
    id: 'saving',
    accountNumber: '100000000003',
    type: 'saving',
    currency: 'VND',
    balanceMinor: '12500000',
    status: 'active',
    isDemo: true,
    annualRateBps: 600,
    monthlyProfitMinor: '62500',
  ),
  BankAccount(
    id: 'mortgage',
    accountNumber: '100000000004',
    type: 'mortgage',
    currency: 'VND',
    balanceMinor: '0',
    status: 'active',
    isDemo: true,
    monthlyDueMinor: '4250000',
    biweeklyDueMinor: '1961539',
    nextDueOn: '2026-12-15',
    principalRemainingMinor: '480000000',
  ),
];

Future<void> _fonts(WidgetTester tester) async {
  final sdk = Platform.environment['FLUTTER_ROOT'] ?? '../.tools/flutter';
  Future<ByteData> bytes(String path) =>
      File(path).readAsBytes().then(ByteData.sublistView);
  await tester.runAsync(() async {
    final family = FontLoader('BeVietnamPro');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      family.addFont(bytes('assets/fonts/BeVietnamPro-$weight.ttf'));
    }
    await family.load();
    await (FontLoader('MaterialIcons')..addFont(
          bytes(
            '$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
          ),
        ))
        .load();
  });
}

Future<void> _mount(
  WidgetTester tester,
  UserProfile profile, {
  double height = 844,
  double statusInset = 0,
  List<BankAccount> accounts = _accounts,
}) async {
  tester.view.physicalSize = Size(390, height);
  tester.view.devicePixelRatio = 1;
  tester.view.padding = FakeViewPadding(top: statusInset);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPadding);
  await _fonts(tester);
  final session = SessionController(
    auth: FakeAuth()
      ..userId = profile.id
      ..accessToken = 'test-token',
    profiles: FakeProfiles()..fetch = (_) async => profile,
  );
  await session.loadProfile();
  final credentials = SessionOwner(Port());
  await credentials.signIn('', '');
  addTearDown(credentials.dispose);
  await tester.pumpWidget(
    RepaintBoundary(
      key: _key,
      child: NeneApp(
        controller: session,
        banking: FakeBanking()..accounts = (_) async => accounts,
        security: SecurityApi(
          baseUrl: _base,
          owner: credentials,
          client: _offline,
        ),
        history: AccountHistoryApi(baseUrl: _base, client: _offline),
        branches: BranchesApi(baseUrl: _base, client: _offline),
        assistant: AssistantApi(baseUrl: _base, client: _offline),
        savingsPolicy: SavingsPolicyApi(baseUrl: _base, client: _offline),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _shoot(WidgetTester tester, String name) async {
  await tester.pumpAndSettle();
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(_key));
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('../.tmp/ui-review/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(data!.buffer.asUint8List());
    image.dispose();
  });
  expect(tester.takeException(), isNull);
}

void main() {
  testWidgets('capture customer home', (tester) async {
    if (!_capture) return;
    await _mount(tester, _an);
    await _shoot(tester, 'customer-home');
    final saving = find.text('Saving account');
    await tester.ensureVisible(saving);
    await tester.tap(saving);
    await tester.pumpAndSettle();
    expect(find.text('Your accounts'), findsOneWidget);
    expect(find.text('Estimated monthly profit: 62,500 VND'), findsOneWidget);
    await _shoot(tester, 'customer-accounts');

    await tester.tap(find.widgetWithText(ChoiceChip, 'Mortgage'));
    await tester.pumpAndSettle();
    expect(find.text('Monthly repayment'), findsOneWidget);
    expect(find.text('Estimated monthly profit: 62,500 VND'), findsNothing);

    await tester.tap(find.text('Services'));
    await _shoot(tester, 'customer-services');
    final deposit = tester.widget<Text>(find.text('Deposit'));
    expect(deposit.style?.fontWeight, FontWeight.w400);
    await openProfileSignOut(tester);
    await _shoot(tester, 'customer-sign-out');
  });

  testWidgets('capture home with one zero-balance checking account', (
    tester,
  ) async {
    if (!_capture) return;
    await _mount(
      tester,
      _an,
      accounts: const [
        BankAccount(
          id: 'checking',
          accountNumber: '100000000007',
          type: 'checking',
          currency: 'VND',
          balanceMinor: '0',
          status: 'active',
        ),
      ],
    );
    final hero = find.byType(BalanceCard);
    final balance = find.descendant(
      of: hero,
      matching: find.text('0 VND', findRichText: true),
    );
    expect(balance, findsOneWidget);
    expect(find.text('Available balance'), findsOneWidget);
    expect(
      find.descendant(of: hero, matching: find.text('100000000007')),
      findsNothing,
    );
    expect(find.text('Transfer'), findsOneWidget);
    expect(find.text('History'), findsOneWidget);
    expect(find.text('Bills'), findsOneWidget);
    expect(find.text('Your accounts'), findsOneWidget);
    expect(find.text('Checking account'), findsOneWidget);
    expect(find.text('100000000007'), findsOneWidget);
    expect(find.byTooltip('Copy account number'), findsOneWidget);
    await _shoot(tester, 'customer-home-zero');

    await tester.tap(find.byTooltip('Hide balance'));
    await tester.pumpAndSettle();
    expect(find.text('0 VND', findRichText: true), findsNothing);
    await _shoot(tester, 'customer-home-zero-hidden');
    await tester.tap(find.byTooltip('Show balance'));
    await tester.pumpAndSettle();
    expect(balance, findsOneWidget);

    await tester.tap(find.text('Bills'));
    await tester.pumpAndSettle();
    expect(find.byType(PaymentsScreen), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(balance, findsOneWidget);

    final account = find.text('Checking account');
    await tester.ensureVisible(account);
    await tester.tap(account);
    await tester.pumpAndSettle();
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      1,
    );
    expect(hero, findsNothing);
  });

  testWidgets('capture full customer home', (tester) async {
    if (!_capture) return;
    await _mount(tester, _an, height: 1500);
    await _shoot(tester, 'customer-home-full');
  });

  testWidgets('capture customer profile and assistant tabs', (tester) async {
    if (!_capture) return;
    await _mount(tester, _an, statusInset: 32);
    await tester.tap(find.text('Profile'));
    await _shoot(tester, 'customer-profile');

    await tester.tap(find.text('Assistant'));
    await _shoot(tester, 'customer-assistant');
  });

  testWidgets('change the display language from Profile settings', (
    tester,
  ) async {
    await _mount(tester, _an, statusInset: 32);
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Language'));
    await tester.tap(find.text('Language'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tiếng Việt'));
    await tester.pumpAndSettle();

    expect(find.text('Hồ sơ của bạn'), findsOneWidget);
    expect(find.text('Ngôn ngữ'), findsOneWidget);
    expect(find.text('Tiếng Việt'), findsOneWidget);
    expect(find.text('Nguyễn Văn An'), findsOneWidget);
    if (_capture) await _shoot(tester, 'customer-profile-vi');

    tester.view.physicalSize = const Size(320, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    if (_capture) await _shoot(tester, 'customer-profile-vi-large-text');
    final signOut = find.text('Đăng xuất khỏi Nene');
    await tester.ensureVisible(signOut);
    await tester.pumpAndSettle();
    expect(signOut.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(390, 844);
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Trang chủ'));
    await tester.pumpAndSettle();
    expect(find.text('Số dư khả dụng'), findsOneWidget);
    expect(find.text('Tài khoản thanh toán'), findsOneWidget);
    expect(find.text('3,000,000 VND'), findsOneWidget);
    if (_capture) await _shoot(tester, 'customer-home-vi');

    tester.view.physicalSize = const Size(320, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    if (_capture) await _shoot(tester, 'customer-home-vi-large-text');

    final scroll = find.byType(Scrollable).first;
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -350),
    );
    await tester.pumpAndSettle();
    expect(
      tester.state<ScrollableState>(scroll).position.pixels,
      greaterThan(0),
    );
    await tester.tap(find.byType(NavigationDestination).at(1));
    await tester.pumpAndSettle();
    expect(tester.state<ScrollableState>(scroll).position.pixels, 0);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byType(NavigationDestination).at(2));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'Liên ngân hàng'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await signOutFromProfile(
      tester,
      label: 'Đăng xuất',
      profileLabel: 'Hồ sơ',
      actionLabel: 'Đăng xuất khỏi Nene',
    );
    expect(find.text('Đăng nhập'), findsOneWidget);
    await tester.tap(find.text('Tiếng Việt'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text('Welcome to Nene'), findsOneWidget);
  });

  testWidgets('capture officer workspace', (tester) async {
    if (!_capture) return;
    await _mount(tester, _officer);
    await _shoot(tester, 'officer-home');
  });

  testWidgets('capture officer profile tab', (tester) async {
    if (!_capture) return;
    await _mount(tester, _officer);
    await tester.tap(find.text('Profile'));
    await _shoot(tester, 'officer-profile');
  });
}
