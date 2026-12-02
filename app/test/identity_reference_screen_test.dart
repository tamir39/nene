import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nene_app/data/face_check.dart';
import 'package:nene_app/data/identity_repository.dart';
import 'package:nene_app/nene_app.dart';
import 'package:nene_app/session_controller.dart';
import 'package:nene_app/ui/identity_reference_screen.dart';
import 'package:nene_app/ui/nene_brand.dart';

import 'identity_test_doubles.dart';
import 'test_doubles.dart';

const captureKey = ValueKey('identity-capture-boundary');
final captureUi = Platform.environment['NENE_CAPTURE_UI'] == '1';

ThemeData testTheme() {
  final theme = neneTheme();
  return captureUi
      ? theme.copyWith(
          textTheme: theme.textTheme.apply(fontFamily: 'NeneTestRoboto'),
          filledButtonTheme: FilledButtonThemeData(
            style: theme.filledButtonTheme.style!.copyWith(
              textStyle: const WidgetStatePropertyAll(
                TextStyle(
                  fontFamily: 'NeneTestRoboto',
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        )
      : theme;
}

Future<void> settlePhoto(WidgetTester tester) async {
  for (var attempt = 0; attempt < 30; attempt++) {
    await tester.pump();
    await tester.runAsync(
      () async => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    if (find.byType(LinearProgressIndicator).evaluate().isEmpty &&
        find.byType(CircularProgressIndicator).evaluate().isEmpty) {
      break;
    }
  }
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, String text) async {
  await tester.pump();
  final target = find.text(text);
  await tester.ensureVisible(target);
  await tester.pump();
  await tester.tap(target);
  await settlePhoto(tester);
}

Future<void> capture(WidgetTester tester, String name) async {
  if (!captureUi) return;
  for (final element in find.byType(Image).evaluate()) {
    final widget = element.widget as Image;
    await tester.runAsync(() => precacheImage(widget.image, element));
  }
  await tester.pumpAndSettle();
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(captureKey),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('../.tmp/identity-ui/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(data!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  setUpAll(() async {
    if (!captureUi) return;
    final sdk = Platform.environment['FLUTTER_ROOT'] ?? '../.tools/flutter';
    final font = FontLoader('NeneTestRoboto')
      ..addFont(
        File(
          '$sdk/bin/cache/artifacts/material_fonts/roboto-regular.ttf',
        ).readAsBytes().then(ByteData.sublistView),
      );
    final icons = FontLoader('MaterialIcons')
      ..addFont(
        File(
          '$sdk/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
        ).readAsBytes().then(ByteData.sublistView),
      );
    await font.load();
    await icons.load();
  });
  late FakeAuth auth;
  late FakeProfiles profiles;
  late SessionController session;
  late FakeIdentity repository;
  late FakePhotos photos;
  late FakeFaceCheck faces;

  setUp(() {
    auth = FakeAuth();
    profiles = FakeProfiles();
    session = SessionController(auth: auth, profiles: profiles);
    repository = FakeIdentity();
    photos = FakePhotos();
    faces = FakeFaceCheck();
  });

  Future<void> mount(
    WidgetTester tester, {
    bool officer = false,
    double scale = 1,
  }) async {
    if (officer) {
      profiles.fetch = (_) async => officerProfile;
      repository.value = IdentitySummary.fromJson(
        identityJson(
          status: 'submitted',
          version: 3,
          customerId: 'customer-id',
        ),
      );
    }
    await session.signIn('demo@example.test', 'synthetic-password');
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: testTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: RepaintBoundary(
          key: captureKey,
          child: Scaffold(
            appBar: AppBar(title: const NeneLogo(size: 30)),
            body: IdentityReferenceScreen(
              session: session,
              repository: repository,
              photos: photos,
              faceCheck: faces,
              customerId: officer ? 'customer-id' : null,
            ),
          ),
        ),
      ),
    );
    await settlePhoto(tester);
  }

  tearDown(() async {
    session.dispose();
    await auth.events.close();
  });

  testWidgets(
    'customer capture preview, retake, private save and submit stay distinct',
    (tester) async {
      await mount(tester);
      final start = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Start reference'),
      );
      expect(start.onPressed, isNull);
      await tap(
        tester,
        'I accept this notice and will use an approved test photo.',
      );
      await tap(tester, 'Start reference');
      await tap(tester, 'Take photo');
      expect(find.text('Photo preview · not uploaded'), findsOneWidget);
      expect(repository.uploadKeys, isEmpty);
      expect(find.text('Submit reference'), findsNothing);
      await tap(tester, 'Retake photo');
      await tap(tester, 'Save photo privately');
      expect(find.text('Private reference photo'), findsOneWidget);
      await tap(tester, 'Submit reference');
      expect(find.text('Awaiting officer review'), findsOneWidget);
      expect(find.text('Accept reference'), findsNothing);
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, 1500),
      );
      await tester.pumpAndSettle();
      await capture(tester, 'customer-submitted-390');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  Future<void> startDraft(WidgetTester tester) async {
    await mount(tester);
    await tap(
      tester,
      'I accept this notice and will use an approved test photo.',
    );
    await tap(tester, 'Start reference');
  }

  testWidgets('one detected face lets the photo be saved privately', (
    tester,
  ) async {
    await startDraft(tester);
    await tap(tester, 'Take photo');
    expect(faces.checked, hasLength(1));
    expect(find.text('Photo preview · not uploaded'), findsOneWidget);
    expect(find.textContaining('face check'), findsNothing);
    await tap(tester, 'Save photo privately');
    expect(repository.uploadKeys, hasLength(1));
    expect(find.text('Private reference photo'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  for (final (result, reason) in [
    (
      FaceCheckResult.noFace,
      'No face found. Use good light and face the camera.',
    ),
    (
      FaceCheckResult.multipleFaces,
      'More than one face found. Only you should be in the photo.',
    ),
    (
      FaceCheckResult.faceTooSmall,
      'Face too small. Move closer so your face fills more of the photo.',
    ),
  ]) {
    testWidgets('${result.name} blocks that photo and offers a retake', (
      tester,
    ) async {
      faces.result = result;
      await startDraft(tester);
      await tap(tester, 'Take photo');
      expect(find.textContaining(reason), findsOneWidget);
      expect(find.textContaining('This photo was not kept.'), findsOneWidget);
      expect(find.text('No photo yet'), findsOneWidget);
      expect(find.text('Photo preview · not uploaded'), findsNothing);
      expect(find.text('Save photo privately'), findsNothing);
      await capture(tester, 'face-${result.name}-390');
      faces.result = FaceCheckResult.oneFace;
      await tap(tester, 'Retake photo');
      expect(find.textContaining(reason), findsNothing);
      await tap(tester, 'Save photo privately');
      expect(faces.checked, hasLength(2));
      expect(repository.uploadKeys, hasLength(1));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  for (final (result, note) in [
    (
      FaceCheckResult.unavailable,
      'The face check runs in the Android app. An officer still reviews this photo.',
    ),
    (
      FaceCheckResult.failed,
      'The face check could not run on this photo. An officer still reviews it.',
    ),
  ]) {
    testWidgets('${result.name} face check allows the photo with a note', (
      tester,
    ) async {
      faces.result = result;
      await startDraft(tester);
      await tap(tester, 'Take photo');
      expect(find.text('Photo preview · not uploaded'), findsOneWidget);
      expect(find.text(note), findsOneWidget);
      await capture(tester, 'face-${result.name}-390');
      await tap(tester, 'Save photo privately');
      expect(repository.uploadKeys, hasLength(1));
      expect(find.text(note), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets(
    'officer requires confirmation, reviews exact customer and accepts reference only',
    (tester) async {
      await mount(tester, officer: true);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Accept reference'),
            )
            .onPressed,
        isNull,
      );
      await capture(tester, 'officer-review-top-390');
      await tap(
        tester,
        'I’ve checked that the photo belongs to this customer.',
      );
      await tester.ensureVisible(find.text('Accept reference'));
      await capture(tester, 'officer-review-actions-390');
      await tap(tester, 'Accept reference');
      expect(
        find.textContaining('Accept reference for Demo Student, revision 1?'),
        findsOneWidget,
      );
      expect(repository.reviewActions, isEmpty);
      await tap(tester, 'Confirm review decision');
      expect(repository.reviewActions, ['accept_reference']);
      expect(find.text('Reference accepted'), findsOneWidget);
      expect(find.textContaining('does not complete eKYC'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'officer correction and 200 percent text remain operable on a narrow phone',
    (tester) async {
      await mount(tester, officer: true, scale: 2);
      await capture(tester, 'officer-review-390-text200');
      final reason = find.byType(TextField);
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      addTearDown(tester.view.resetViewInsets);
      await tester.ensureVisible(reason);
      await tester.enterText(reason, 'Please provide a clearer photo.');
      await tester.pump();
      final clear = find.byTooltip('Clear text');
      await tester.ensureVisible(clear);
      await tester.tap(clear);
      await tester.pump();
      expect(tester.widget<TextField>(reason).controller!.text, isEmpty);
      expect(
        tester
            .widget<OutlinedButton>(
              find.ancestor(
                of: find.text('Request correction'),
                matching: find.byWidgetPredicate(
                  (widget) => widget is OutlinedButton,
                ),
              ),
            )
            .onPressed,
        isNull,
      );
      await tester.enterText(reason, 'Please provide a clearer photo.');
      await tester.ensureVisible(find.text('Request correction'));
      await tester.pump();
      await capture(tester, 'officer-review-actions-390-text200-keyboard');
      await tap(tester, 'Request correction');
      await tap(tester, 'Confirm review decision');
      expect(repository.reviewActions, ['request_changes']);
      expect(find.text('Changes requested'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'sign out removes reference preview and inline review confirmation',
    (tester) async {
      auth.userId = 'user-id';
      auth.accessToken = 'test-token';
      profiles.fetch = (_) async => officerProfile;
      repository.value = IdentitySummary.fromJson(
        identityJson(
          status: 'submitted',
          version: 3,
          customerId: 'customer-id',
        ),
      );
      await tester.pumpWidget(
        NeneApp(
          controller: session,
          banking: FakeBanking(),
          identity: repository,
          photos: photos,
          faceCheck: faces,
        ),
      );
      await settlePhoto(tester);
      await tap(tester, 'Find a customer');
      await tester.enterText(find.byType(TextField), 'New');
      await tap(tester, 'Search customers');
      await tap(tester, 'View customer');
      await tap(tester, 'Review reference photo');
      await tap(
        tester,
        'I’ve checked that the photo belongs to this customer.',
      );
      await tap(tester, 'Accept reference');
      await session.signOut();
      await tester.pumpAndSettle();
      expect(find.text('Welcome to Nene'), findsOneWidget);
      expect(find.text('Confirm review decision'), findsNothing);
      expect(find.text('Private reference photo'), findsNothing);
      // NeneApp owns and disposes the session.
      await tester.pumpWidget(const SizedBox());
      session = SessionController(auth: auth, profiles: profiles);
    },
  );
}
