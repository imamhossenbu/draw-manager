import 'dart:async';

import 'package:draw_manager/features/notifications/push_service.dart';
import 'package:draw_manager/features/session/session_controller.dart';
import 'package:draw_manager/router.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MockClient extends Mock implements SupabaseClient {}

class MockAuth extends Mock implements GoTrueClient {}

class MockPush extends Mock implements PushService {}

Session sessionFor(String id) => Session(
      accessToken: 't',
      tokenType: 'bearer',
      user: User(id: id, appMetadata: const {}, userMetadata: const {}, aud: '', createdAt: ''),
    );

Map<String, dynamic> profileRow(String id, {bool mustChange = false, bool blocked = false, String name = 'করিম'}) => {
      'id': id,
      'full_name': name,
      'phone': '+8801712345678',
      'email': null,
      'email_verified': false,
      'must_change_password': mustChange,
      'is_blocked': blocked,
      'avatar_url': null,
    };

/// A SessionController over a fake auth stream and fake row loaders: never touches a backend.
class Harness {
  Harness({this.config}) {
    when(() => client.auth).thenReturn(auth);
    when(() => auth.onAuthStateChange).thenAnswer((_) => events.stream);
    when(() => auth.currentUser).thenAnswer((_) => _session?.user);
    when(() => auth.currentSession).thenAnswer((_) => _session);
    when(() => auth.signOut()).thenAnswer((_) async {
      _session = null;
      events.add(const AuthState(AuthChangeEvent.signedOut, null));
    });
    when(() => push.registerFor(client)).thenAnswer((_) async {});
    when(() => push.unregister(client)).thenAnswer((_) async {});
  }

  final client = MockClient();
  final auth = MockAuth();
  final push = MockPush();
  final events = StreamController<AuthState>.broadcast();
  final Map<String, dynamic>? config;
  Session? _session;

  /// What the next profiles read does: return a row, or throw.
  Future<Map<String, dynamic>> Function(String uid) profile = (uid) async => profileRow(uid);
  int profileReads = 0;

  late final SessionController s = SessionController(
    client,
    push: push,
    configLoader: (_, _) async => config ?? (throw Exception('offline')),
    profileLoader: (_, uid) {
      profileReads++;
      return profile(uid!);
    },
  );

  Future<void> start() async {
    s; // build it
    while (!events.hasListener) {
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
  }

  Future<void> emit(AuthChangeEvent e, String? uid) async {
    _session = uid == null ? null : sessionFor(uid);
    events.add(AuthState(e, _session));
    await pump();
  }

  Future<void> pump() => Future<void>.delayed(const Duration(milliseconds: 10));

  /// Where the router would send a user who is on [location].
  String? redirect(String location) => redirectFor(
        location: location,
        gate: s.gate,
        signedIn: s.session != null,
        profileLoaded: s.profileLoaded,
        profileError: s.profileError != null,
        mustChangePassword: s.profile?.mustChangePassword ?? false,
        blocked: s.profile?.isBlocked ?? false,
      );

  Future<void> close() async {
    s.dispose();
    await events.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('signed out: profile loaded as null, sent to login, no deep link', () async {
    final h = Harness();
    await h.start();
    await h.emit(AuthChangeEvent.initialSession, null);
    expect(h.s.profileLoaded, isTrue);
    expect(h.s.profile, isNull);
    expect(h.s.profileError, isNull);
    expect(h.s.readyForDeepLink, isFalse);
    expect(h.redirect('/home'), '/login');
    expect(h.profileReads, 0);
    await h.close();
  });

  test('loading: until the profile arrives the app waits on the splash', () async {
    final h = Harness();
    final row = Completer<Map<String, dynamic>>();
    h.profile = (_) => row.future;
    await h.start();
    await h.emit(AuthChangeEvent.initialSession, 'u1');
    expect(h.s.profileLoaded, isFalse);
    expect(h.s.readyForDeepLink, isFalse);
    expect(h.redirect('/home'), '/splash');

    row.complete(profileRow('u1'));
    await h.pump();
    expect(h.s.profileLoaded, isTrue);
    expect(h.s.profile?.id, 'u1');
    expect(h.s.readyForDeepLink, isTrue);
    expect(h.redirect('/splash'), '/home');
    verify(() => h.push.registerFor(h.client)).called(1);
    await h.close();
  });

  test('offline app_config never blocks the app', () async {
    final h = Harness();
    await h.start();
    expect(h.s.config, isNull);
    expect(h.s.gate, GateStatus.ok);
    await h.close();
  });

  test('maintenance from app_config sends everyone to the maintenance screen', () async {
    final h = Harness(config: {'maintenance': true});
    await h.start();
    expect(h.s.gate, GateStatus.maintenance);
    expect(h.redirect('/home'), '/maintenance');
    await h.close();
  });

  test('profile error on the first load is fatal: splash error screen', () async {
    final h = Harness();
    h.profile = (_) async => throw Exception('timeout');
    await h.start();
    await h.emit(AuthChangeEvent.initialSession, 'u1');
    expect(h.s.profileLoaded, isTrue);
    expect(h.s.profile, isNull);
    expect(h.s.profileError, isNotNull);
    expect(h.s.readyForDeepLink, isFalse);
    expect(h.redirect('/home'), '/splash');

    // "আবার চেষ্টা" on the splash reloads; success clears the error
    h.profile = (uid) async => profileRow(uid);
    await h.s.reloadProfile();
    expect(h.s.profileError, isNull);
    expect(h.redirect('/splash'), '/home');
    await h.close();
  });

  test('profile error on a reload keeps the loaded profile and the user on their screen', () async {
    final h = Harness();
    await h.start();
    await h.emit(AuthChangeEvent.initialSession, 'u1');
    expect(h.redirect('/profile'), isNull);

    h.profile = (_) async => throw Exception('timeout'); // e.g. after saving the name
    await h.s.reloadProfile();
    expect(h.profileReads, 2);
    expect(h.s.profileError, isNull);
    expect(h.s.profile?.id, 'u1');
    expect(h.s.profile?.fullName, 'করিম');
    expect(h.redirect('/profile'), isNull);
    expect(h.s.readyForDeepLink, isTrue);
    await h.close();
  });

  test('a successful reload shows the new name', () async {
    final h = Harness();
    await h.start();
    await h.emit(AuthChangeEvent.initialSession, 'u1');
    h.profile = (uid) async => profileRow(uid, name: 'নতুন নাম');
    await h.s.reloadProfile();
    expect(h.s.profile?.fullName, 'নতুন নাম');
    await h.close();
  });

  test('blocked and must-change profiles go to their screens and hold back deep links', () async {
    final h = Harness();
    h.profile = (uid) async => profileRow(uid, blocked: true);
    await h.start();
    await h.emit(AuthChangeEvent.initialSession, 'u1');
    expect(h.redirect('/home'), '/blocked');
    expect(h.s.readyForDeepLink, isFalse);
    verifyNever(() => h.push.registerFor(h.client)); // never for a blocked profile

    h.profile = (uid) async => profileRow(uid, mustChange: true);
    await h.s.reloadProfile();
    expect(h.redirect('/home'), '/change-password');
    expect(h.s.readyForDeepLink, isFalse);
    await h.close();
  });

  test('sign out clears the profile, returns to login and re-registers push on the next login', () async {
    final h = Harness();
    await h.start();
    await h.emit(AuthChangeEvent.initialSession, 'u1');
    verify(() => h.push.registerFor(h.client)).called(1);

    await h.s.signOut();
    await h.pump();
    verify(() => h.push.unregister(h.client)).called(1);
    expect(h.s.session, isNull);
    expect(h.s.profile, isNull);
    expect(h.s.profileLoaded, isTrue);
    expect(h.s.readyForDeepLink, isFalse);
    expect(h.redirect('/home'), '/login');

    await h.emit(AuthChangeEvent.signedIn, 'u1');
    expect(h.s.profile?.id, 'u1');
    verify(() => h.push.registerFor(h.client)).called(1);
    await h.close();
  });

  test('a token refresh for the same user does not reload the profile', () async {
    final h = Harness();
    await h.start();
    await h.emit(AuthChangeEvent.initialSession, 'u1');
    await h.emit(AuthChangeEvent.tokenRefreshed, 'u1');
    expect(h.profileReads, 1);
    expect(h.s.profile?.id, 'u1');
    await h.close();
  });

  group('push tap deep link', () {
    test('a cold-start tap waits through the login gate, then opens once', () async {
      final h = Harness();
      final push = PushService();
      final opened = <String>[];
      void openPending() => openPendingCommittee(push, ready: h.s.readyForDeepLink, go: opened.add);
      push.pendingCommittee.addListener(openPending);
      h.s.addListener(openPending);

      push.handleTapData({'committee_id': 'c1'}); // tap arrives before anything is loaded
      await h.start();
      await h.emit(AuthChangeEvent.initialSession, null); // login screen
      expect(opened, isEmpty);
      expect(push.pendingCommittee.value, 'c1');

      await h.emit(AuthChangeEvent.signedIn, 'u1');
      expect(opened, ['/c/c1']);
      expect(push.pendingCommittee.value, isNull);

      await h.s.reloadProfile(); // later session changes never reopen it
      expect(opened, ['/c/c1']);
      push.pendingCommittee.removeListener(openPending);
      h.s.removeListener(openPending);
      await h.close();
    });

    test('a tap while the user must change the password stays pending', () {
      final push = PushService()..handleTapData({'committee_id': 'c2'});
      final opened = <String>[];
      expect(openPendingCommittee(push, ready: false, go: opened.add), isNull);
      expect(opened, isEmpty);
      expect(push.pendingCommittee.value, 'c2');
      expect(openPendingCommittee(push, ready: true, go: opened.add), 'c2');
      expect(opened, ['/c/c2']);
    });

    test('nothing pending opens nothing', () {
      final opened = <String>[];
      expect(openPendingCommittee(PushService(), ready: true, go: opened.add), isNull);
      expect(opened, isEmpty);
    });
  });
}
