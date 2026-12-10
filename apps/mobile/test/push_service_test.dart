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
    s.dispose();
  });
}
