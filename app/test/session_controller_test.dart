import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nene_app/data/auth_repository.dart';
import 'package:nene_app/data/profile_api.dart';
import 'package:nene_app/data/session_owner.dart';
import 'package:nene_app/data/user_profile.dart';
import 'package:nene_app/session_controller.dart';

import 'test_doubles.dart';

void main() {
  late FakeAuth auth;
  late FakeProfiles profiles;
  late SessionController controller;

  setUp(() {
    auth = FakeAuth();
    profiles = FakeProfiles();
    controller = SessionController(auth: auth, profiles: profiles);
  });
  tearDown(() async {
    controller.dispose();
    await auth.events.close();
  });

  test(
    'resume refreshes an expired token before profile and API work',
    () async {
      var now = DateTime.utc(2030);
      final port = _ResumePort(() => now);
      final owner = SessionOwner(port, clock: () => now);
      final lifecycleAuth = OwnedAuthRepository(owner, clock: () => now);
      final resumedProfiles = FakeProfiles();
      final session = SessionController(
        auth: lifecycleAuth,
        profiles: resumedProfiles,
      );
      addTearDown(() {
        session.dispose();
        lifecycleAuth.dispose();
      });
      final profileRequests = <String>[];
      resumedProfiles.fetch = (token) async {
        profileRequests.add(token);
        if (now.isAfter(DateTime.utc(2030, 1, 1, 0, 10)) &&
            token != 'new-token') {
          throw const ApiException(ApiFailure.unauthorized);
        }
        return demoProfile;
      };

      await session.signIn('student@example.test', 'password');
      final originalGeneration = session.generation;
      session.pause();
      now = now.add(const Duration(minutes: 30));
      final resumed = session.resume();
      final operation = session.authorized(
        (token) async => token,
        role: demoProfile.role,
      );
      await Future<void>.delayed(Duration.zero);
      expect(profileRequests, ['old-token']);
      expect(port.refreshCalls, 1);
      port.refreshed.complete(
        const AuthPair(accessToken: 'new-token', refreshToken: 'new-refresh'),
      );
      await resumed;
      expect(await operation, 'new-token');
      await Future<void>.delayed(Duration.zero);

      expect(profileRequests, ['old-token', 'new-token']);
      expect(session.status, SessionStatus.ready);
      expect(session.generation, originalGeneration);
      expect(port.signOutCalls, 0);
      await session.signOut();
      await session.resume();
      expect(session.status, SessionStatus.signedOut);
      expect(port.refreshCalls, 1);
      expect(port.signOutCalls, 1);
    },
  );

  test('does not use authentication alone as an application role', () async {
    profiles.fetch = (_) async =>
        throw const ApiException(ApiFailure.forbidden);
    await controller.signIn('student@example.test', 'password');
    expect(controller.status, SessionStatus.unavailable);
    expect(controller.profile, isNull);
  });

  test('profile must belong to the current authenticated identity', () async {
    profiles.fetch = (_) async => const UserProfile(
      id: 'another-user',
      email: 'other@example.test',
      displayName: 'Other',
      role: AppRole.officer,
    );
    await controller.signIn('student@example.test', 'password');
    expect(controller.status, SessionStatus.unavailable);
    expect(controller.profile, isNull);
  });

  test('expired session clears protected state and asks for sign-in', () async {
    await controller.signIn('student@example.test', 'password');
    expect(controller.status, SessionStatus.ready);
    profiles.fetch = (_) async =>
        throw const ApiException(ApiFailure.unauthorized);
    await controller.loadProfile();
    expect(controller.status, SessionStatus.signedOut);
    expect(controller.profile, isNull);
    expect(auth.signOutCount, 1);
    expect(controller.message, contains('expired'));
  });

  test(
    'in-flight profile responses cannot restore state after sign-out',
    () async {
      await controller.signIn('student@example.test', 'password');
      final pending = Completer<UserProfile>();
      profiles.fetch = (_) => pending.future;
      final load = controller.loadProfile();
      await controller.signOut();
      pending.complete(demoProfile);
      await load;
      expect(controller.status, SessionStatus.signedOut);
      expect(controller.profile, isNull);
    },
  );

  test('auth stream errors hide profile and recover through retry', () async {
    await controller.signIn('student@example.test', 'password');
    auth.events.addError(Exception('offline'));
    await Future<void>.delayed(Duration.zero);
    expect(controller.status, SessionStatus.unavailable);
    expect(controller.profile, isNull);
    await controller.loadProfile();
    expect(controller.status, SessionStatus.ready);
  });

  test(
    'failed revocation and failed re-login cannot revive an old session',
    () async {
      await controller.signIn('student@example.test', 'password');
      auth.signOutError = Exception('offline');
      await controller.signOut();
      auth.events.add(null);
      await Future<void>.delayed(Duration.zero);
      expect(controller.status, SessionStatus.signedOut);
      auth.signInError = Exception('invalid credentials');
      await controller.signIn('student@example.test', 'wrong password');
      auth.events.add(null);
      await Future<void>.delayed(Duration.zero);
      expect(controller.status, SessionStatus.signedOut);
      expect(controller.profile, isNull);
    },
  );
}

class _ResumePort implements AuthPort {
  _ResumePort(this.clock);

  final DateTime Function() clock;
  final refreshed = Completer<AuthPair>();
  int refreshCalls = 0;
  int signOutCalls = 0;

  @override
  Future<AuthPair> signIn(String email, String password) async =>
      const AuthPair(accessToken: 'old-token', refreshToken: 'old-refresh');

  @override
  Future<AuthPair> refresh(OwnedSession session) {
    refreshCalls++;
    return refreshed.future;
  }

  @override
  Future<OwnedSession> validate(AuthPair pair) async => OwnedSession(
    pair: pair,
    userId: demoProfile.id,
    sessionId: 'resume-session',
    expiresAt: clock().add(const Duration(minutes: 10)),
  );

  @override
  Future<void> signOut(OwnedSession session) async {
    signOutCalls++;
  }
}
