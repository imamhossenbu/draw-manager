import 'dart:async';

import 'package:draw_manager/features/notifications/push_service.dart';
import 'package:draw_manager/features/session/session_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MockClient extends Mock implements SupabaseClient {}

class MockAuth extends Mock implements GoTrueClient {}

class MockPush extends Mock implements PushService {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('without Firebase defines push is disabled and registerFor calls nothing', () async {
    final client = MockClient();
    expect(PushService.enabled, isFalse);
    final push = PushService();
    await push.init();
    await push.registerFor(client);
    await push.unregister(client);
    verifyZeroInteractions(client);
  });

  test('committeeIdOf ignores missing and empty ids', () {
    expect(PushService.committeeIdOf({'committee_id': 'abc'}), 'abc');
    expect(PushService.committeeIdOf({'committee_id': ''}), isNull);
    expect(PushService.committeeIdOf({'kind': 'x'}), isNull);
  });

  test('signOut unregisters the push token before signing out, and survives a push failure', () async {
    final client = MockClient();
    final auth = MockAuth();
    final push = MockPush();
    final calls = <String>[];
    when(() => client.auth).thenReturn(auth);
    when(() => auth.onAuthStateChange).thenAnswer((_) => const Stream<AuthState>.empty());
    when(() => auth.currentUser).thenReturn(null);
    when(() => push.unregister(client)).thenAnswer((_) async {
      calls.add('unregister');
      throw Exception('boom');
    });
    when(() => auth.signOut()).thenAnswer((_) async => calls.add('signOut'));

    final s = SessionController(client, push: push);
    await s.signOut();
    expect(calls, ['unregister', 'signOut']);
    await Future<void>.delayed(const Duration(milliseconds: 20)); // let _start() finish
    s.dispose();
  });

  test('a tap before the app is ready is kept and taken exactly once', () {
    final push = PushService();
    push.handleTapData({'committee_id': ''});
    expect(push.pendingCommittee.value, isNull);
    push.handleTapData({'committee_id': 'c1', 'kind': 'x'});
    expect(push.takePending(), 'c1');
    expect(push.takePending(), isNull);
  });

  test('signOut still completes when unregister never finishes', () async {
    final client = MockClient();
    final auth = MockAuth();
    final push = MockPush();
    var signedOut = false;
    when(() => client.auth).thenReturn(auth);
    when(() => auth.onAuthStateChange).thenAnswer((_) => const Stream<AuthState>.empty());
    when(() => push.unregister(client)).thenAnswer((_) => Completer<void>().future);
    when(() => auth.signOut()).thenAnswer((_) async => signedOut = true);
    final s = SessionController(client, push: push, pushTimeout: const Duration(milliseconds: 50));
    await s.signOut();
    expect(signedOut, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 20)); // let _start() finish
    s.dispose();
  });

  MyProfile profile({bool blocked = false}) => MyProfile(
    id: 'u1',
    fullName: 'এ',
    phone: '+8801700000000',
    emailVerified: false,
    mustChangePassword: false,
    isBlocked: blocked,
  );

  test('push is re-registered after the session ends and the same user returns; never for a blocked profile', () async {
    final client = MockClient();
    final auth = MockAuth();
    final push = MockPush();
    final events = StreamController<AuthState>();
    final user = User(id: 'u1', appMetadata: const {}, userMetadata: const {}, aud: '', createdAt: '');
    when(() => client.auth).thenReturn(auth);
    when(() => auth.onAuthStateChange).thenAnswer((_) => events.stream);
    when(() => auth.currentUser).thenReturn(user);
    when(() => push.registerFor(client)).thenAnswer((_) async {});
    final s = SessionController(client, push: push);
    while (!events.hasListener) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    s.profile = profile();
    s.maybeRegisterPush();
    s.maybeRegisterPush();
    verify(() => push.registerFor(client)).called(1);

    when(() => auth.currentUser).thenReturn(null);
    events.add(AuthState(AuthChangeEvent.signedOut, null)); // expiry / revoked
    await Future<void>.delayed(const Duration(milliseconds: 20));
    when(() => auth.currentUser).thenReturn(user);
    s.profile = profile();
    s.maybeRegisterPush();
    verify(() => push.registerFor(client)).called(1);

    s.profile = profile(blocked: true);
    when(() => auth.currentUser).thenReturn(null);
    events.add(AuthState(AuthChangeEvent.signedOut, null));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    when(() => auth.currentUser).thenReturn(user);
    s.profile = profile(blocked: true);
    s.maybeRegisterPush();
    verifyNever(() => push.registerFor(client));
    s.dispose();
    await events.close();
  });

  test('tabForPushKind maps kinds', () {
    for (final k in ['payment_recorded', 'reminder_due']) {
      expect(tabForPushKind(k), 1, reason: k);
    }
    for (final k in ['draw_result', 'draw_cancelled', 'draw_today', 'date_changed', 'payout_given', 'draw_excluded']) {
      expect(tabForPushKind(k), 2, reason: k);
    }
    for (final k in ['join_request', 'join_approved', 'manager_changed', 'x', null]) {
      expect(tabForPushKind(k), 0, reason: '$k');
    }
  });

  test('pot_changed opens the draw tab', () => expect(tabForPushKind('pot_changed'), 2));

  test('a tapped push opens its tab; tab 0 has no query', () {
    final opened = <String>[];
    for (final (kind, where) in [
      ('draw_result', '/c/c1?tab=draw'),
      ('reminder_due', '/c/c1?tab=kisti'),
      ('join_approved', '/c/c1'),
      (null, '/c/c1'),
    ]) {
      final push = PushService()..handleTapData({'committee_id': 'c1', 'kind': ?kind});
      expect(openPendingCommittee(push, ready: true, go: opened.add), 'c1');
      expect(opened.last, where, reason: '$kind');
      expect(push.pendingKind, isNull, reason: 'taken with the committee');
    }
    // A later tap without a kind does not reuse the previous one.
    final push = PushService()
      ..handleTapData({'committee_id': 'c1', 'kind': 'draw_result'})
      ..handleTapData({'committee_id': 'c2'});
    openPendingCommittee(push, ready: true, go: opened.add);
    expect(opened.last, '/c/c2');
  });
}
