import 'dart:async';

import 'package:draw_manager/features/session/session_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MockClient extends Mock implements SupabaseClient {}

class MockAuth extends Mock implements GoTrueClient {}

Session sessionFor(String id) => Session(
      accessToken: 't',
      tokenType: 'bearer',
      user: User(id: id, appMetadata: const {}, userMetadata: const {}, aud: '', createdAt: ''),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test("a different user signing in never inherits the previous user's profile", () async {
    final client = MockClient();
    final auth = MockAuth();
    final events = StreamController<AuthState>();
    when(() => client.auth).thenReturn(auth);
    when(() => auth.onAuthStateChange).thenAnswer((_) => events.stream);
    when(() => auth.currentUser).thenReturn(sessionFor('u2').user);

    final s = SessionController(client);
    // _start() subscribes to auth changes after its first awaits; wait for that
    while (!events.hasListener) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }

    s.profile = const MyProfile(
        id: 'u1', fullName: 'এ', phone: '+8801700000000', emailVerified: false, mustChangePassword: true, isBlocked: true);
    s.profileLoaded = true;

    events.add(AuthState(AuthChangeEvent.signedIn, sessionFor('u1'))); // first user id recorded
    await Future<void>.delayed(const Duration(milliseconds: 20));
    s.profile = const MyProfile(
        id: 'u1', fullName: 'এ', phone: '+8801700000000', emailVerified: false, mustChangePassword: true, isBlocked: true);
    s.profileLoaded = true;

    events.add(AuthState(AuthChangeEvent.signedIn, sessionFor('u2')));
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(s.profile?.id, isNot('u1'));
    expect(s.profile?.mustChangePassword ?? false, isFalse);
    expect(s.profile?.isBlocked ?? false, isFalse);
    s.dispose();
    await events.close();
  });
}
