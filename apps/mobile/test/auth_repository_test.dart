import 'dart:async';
import 'package:draw_manager/core/errors.dart';
import 'package:draw_manager/features/auth/auth_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MockClient extends Mock implements SupabaseClient {}

class MockAuth extends Mock implements GoTrueClient {}

class MockFunctions extends Mock implements FunctionsClient {}

class FakeUserAttributes extends Fake implements UserAttributes {}

void main() {
  late MockClient client;
  late MockAuth auth;
  late MockFunctions fns;
  late List<String> calls;
  var reloads = 0;

  setUpAll(() => registerFallbackValue(FakeUserAttributes()));

  setUp(() {
    client = MockClient();
    auth = MockAuth();
    fns = MockFunctions();
    calls = [];
    reloads = 0;
    when(() => client.auth).thenReturn(auth);
    when(() => client.functions).thenReturn(fns);
    when(() => auth.signInWithPassword(email: any(named: 'email'), password: any(named: 'password')))
        .thenAnswer((_) async => AuthResponse());
    when(() => fns.invoke(any(), body: any(named: 'body')))
        .thenAnswer((_) async => FunctionResponse(data: {'ok': true}, status: 200));
    when(() => auth.updateUser(any())).thenAnswer((_) async {
      calls.add('updateUser');
      return UserResponse.fromJson(<String, dynamic>{
        'id': 'u',
        'aud': '',
        'created_at': '',
        'app_metadata': <String, dynamic>{},
        'user_metadata': <String, dynamic>{},
      });
    });
    when(() => client.rpc(any())).thenAnswer((_) {
      calls.add('rpc');
      return FakePostgrest();
    });
  });

  AuthRepository repo() => AuthRepository(client, reloadProfile: () async {
        calls.add('reload');
        reloads++;
      });

  test('signIn sends the synthetic email for any way of writing the number', () async {
    for (final input in ['০১৭১২৩৪৫৬৭৮', '+880 1712-345678', '8801712345678', '01712345678']) {
      await repo().signIn(phone: input, password: 'secret1');
    }
    verify(() => auth.signInWithPassword(email: '8801712345678@phone.drawmanager.app', password: 'secret1'))
        .called(4);
  });

  test('signUp calls the signup function with the normalized phone, then signs in', () async {
    await repo().signUp(name: 'করিম', phone: '০১৭১২৩৪৫৬৭৮', password: 'secret1');
    verifyInOrder([
      () => fns.invoke('signup', body: {'full_name': 'করিম', 'phone': '+8801712345678', 'password': 'secret1'}),
      () => auth.signInWithPassword(email: '8801712345678@phone.drawmanager.app', password: 'secret1'),
    ]);
  });

  test('invalid phone fails before any network call', () async {
    for (final f in [
      () => repo().signIn(phone: '12345', password: 'secret1'),
      () => repo().signUp(name: 'করিম', phone: '12345', password: 'secret1'),
      () => repo().sendReset('12345'),
      () => repo().confirmReset(phone: '12345', code: '123456', newPassword: 'secret1'),
    ]) {
      Object? err;
      try {
        await f();
      } catch (e) {
        err = e;
      }
      expect(err, isNotNull);
      expect(hintOf(err!), 'INVALID_PHONE');
    }
    verifyNever(() => auth.signInWithPassword(email: any(named: 'email'), password: any(named: 'password')));
    verifyNever(() => fns.invoke(any(), body: any(named: 'body')));
  });

  test('sendReset and confirmReset post to email-code with an action', () async {
    await repo().sendReset('01712345678');
    await repo().confirmReset(phone: '01712345678', code: '123456', newPassword: 'newpass1');
    verify(() => fns.invoke('email-code', body: {'action': 'send_reset', 'phone': '+8801712345678'})).called(1);
    verify(() => fns.invoke('email-code', body: {
          'action': 'confirm_reset',
          'phone': '+8801712345678',
          'code': '123456',
          'new_password': 'newpass1',
        })).called(1);
  });

  test('changePassword updates, marks changed, then reloads the profile (in that order)', () async {
    await repo().changePassword('newpass1');
    expect(calls, ['updateUser', 'rpc', 'reload']);
    expect(reloads, 1);
  });
}

class FakePostgrest extends Fake implements PostgrestFilterBuilder<dynamic> {
  @override
  Future<U> then<U>(FutureOr<U> Function(dynamic value) onValue, {Function? onError}) async => onValue(null);
}
