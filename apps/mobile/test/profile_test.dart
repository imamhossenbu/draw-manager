import 'dart:async';
import 'dart:typed_data';

import 'package:draw_manager/core/theme.dart';
import 'package:draw_manager/features/home/account_sheet.dart';
import 'package:draw_manager/features/profile/profile_repository.dart';
import 'package:draw_manager/features/profile/profile_screen.dart';
import 'package:draw_manager/features/session/session_controller.dart';
import 'package:draw_manager/widgets/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MockClient extends Mock implements SupabaseClient {}

class MockAuth extends Mock implements GoTrueClient {}

const _uid = 'u1';
const _base = 'https://ref.supabase.co/storage/v1/object/public/avatars/';

/// Records every Storage and RPC call in order; never touches the network.
class FakeRemote implements ProfileRemote {
  final log = <String>[];
  final rpcArgs = <(String, String?)>[];
  Object? rpcError;
  Completer<void>? uploadGate;

  @override
  String? get uid => _uid;

  @override
  Future<void> upload(String path, Uint8List bytes) async {
    log.add('upload $path');
    await uploadGate?.future;
  }

  @override
  String publicUrl(String path) => '$_base$path';

  @override
  Future<void> remove(String path) async => log.add('remove $path');

  @override
  Future<void> updateProfile(String fullName, String? avatarUrl) async {
    log.add('rpc');
    rpcArgs.add((fullName, avatarUrl));
    if (rpcError != null) throw rpcError!;
  }
}

class TestSession extends SessionController {
  TestSession._(super.client);
  factory TestSession(MyProfile p) {
    final client = MockClient();
    final auth = MockAuth();
    when(() => client.auth).thenReturn(auth);
    when(() => auth.onAuthStateChange).thenAnswer((_) => const Stream<AuthState>.empty());
    return TestSession._(client)..profile = p;
  }

  void setProfile(MyProfile p) {
    profile = p;
    notifyListeners();
  }
}

MyProfile prof({String name = 'করিম হোসেন', String? avatar}) => MyProfile(
    id: _uid,
    fullName: name,
    phone: '+8801812990011',
    emailVerified: false,
    mustChangePassword: false,
    isBlocked: false,
    avatarUrl: avatar);

/// A repository whose reload copies what the fake server now holds into the session.
ProfileRepository repoFor(FakeRemote remote, TestSession s) => ProfileRepository(remote,
    clock: () => DateTime.fromMillisecondsSinceEpoch(1765000000000), reloadProfile: () async {
  final last = remote.rpcArgs.last;
  s.setProfile(prof(name: last.$1, avatar: last.$2));
});

Future<(FakeRemote, TestSession)> pumpProfile(WidgetTester t,
    {String? avatar, PhotoPicker? picker, FakeRemote? remote}) async {
  t.view.physicalSize = const Size(400, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final r = remote ?? FakeRemote();
  final s = TestSession(prof(avatar: avatar));
  await t.pumpWidget(ProviderScope(
    overrides: [
      sessionProvider.overrideWithValue(s),
      profileRepositoryProvider.overrideWithValue(repoFor(r, s)),
      photoPickerProvider.overrideWithValue(picker ?? (_) async => null),
    ],
    child: MaterialApp(theme: buildTheme(), home: const ProfileScreen()),
  ));
  await t.pumpAndSettle();
  return (r, s);
}

FilledButton saveButton(WidgetTester t) =>
    t.widget<FilledButton>(find.descendant(of: find.byKey(const ValueKey('profile-save')), matching: find.byType(FilledButton)));

final _png = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01,
  0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00, 0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

// No EasyLocalization here: tr() returns the key.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ProfileRepository', () {
    test('upload: storage first, then the RPC with the public URL, then the old object goes', () async {
      final r = FakeRemote();
      final s = TestSession(prof(avatar: '${_base}u1/1.jpg'));
      final url = await repoFor(r, s).uploadPhoto(_png, fullName: 'করিম', previousUrl: '${_base}u1/1.jpg');
      expect(url, '${_base}u1/1765000000000.jpg');
      expect(r.log, ['upload u1/1765000000000.jpg', 'rpc', 'remove u1/1.jpg']);
      expect(r.rpcArgs.single, ('করিম', url));
      expect(s.profile!.avatarUrl, url, reason: 'the session profile is refreshed');
    });

    test('upload never deletes a photo outside our bucket or another folder', () async {
      for (final old in ['https://elsewhere.example/a.jpg', '${_base}someone/1.jpg', null]) {
        final r = FakeRemote();
        await repoFor(r, TestSession(prof())).uploadPhoto(_png, fullName: 'x', previousUrl: old);
        expect(r.log.where((l) => l.startsWith('remove')), isEmpty, reason: '$old');
      }
    });

    test('a failed RPC removes the new upload and rethrows', () async {
      final r = FakeRemote()..rpcError = const PostgrestException(message: 'x', hint: 'INVALID_AVATAR');
      await expectLater(
          repoFor(r, TestSession(prof())).uploadPhoto(_png, fullName: 'x', previousUrl: '${_base}u1/1.jpg'),
          throwsA(isA<PostgrestException>()));
      expect(r.log, ['upload u1/1765000000000.jpg', 'rpc', 'remove u1/1765000000000.jpg']);
    });

    test('remove: the RPC with null, then the object goes', () async {
      final r = FakeRemote();
      final s = TestSession(prof(avatar: '${_base}u1/1.jpg'));
      await repoFor(r, s).removePhoto(fullName: 'করিম', currentUrl: '${_base}u1/1.jpg');
      expect(r.log, ['rpc', 'remove u1/1.jpg']);
      expect(r.rpcArgs.single, ('করিম', null));
      expect(s.profile!.avatarUrl, isNull);
    });
  });

  test('full name: required, at most 60 characters', () {
    expect(validateFullName('  '), 'profile.nameRequired');
    expect(validateFullName('ক' * 60), isNull);
    expect(validateFullName('ক' * 61), 'profile.nameTooLong');
  });

  testWidgets('save is disabled until something changes, then saves the name and keeps the photo', (t) async {
    final (r, s) = await pumpProfile(t, avatar: '${_base}u1/1.jpg');
    expect(find.text('profile.title'), findsOneWidget);
    expect(find.text('০১৮১২-৯৯০০১১'), findsOneWidget);
    expect(find.text('profile.phoneNote'), findsOneWidget);
    expect(saveButton(t).onPressed, isNull);

    await t.enterText(find.byType(TextFormField), 'করিম হোসেন'); // same as saved: still nothing to save
    await t.pump();
    expect(saveButton(t).onPressed, isNull);

    await t.enterText(find.byType(TextFormField), '  রহিম  ');
    await t.pump();
    expect(saveButton(t).onPressed, isNotNull);
    await t.tap(find.byKey(const ValueKey('profile-save')));
    await t.pumpAndSettle();
    expect(r.rpcArgs.single, ('রহিম', '${_base}u1/1.jpg'));
    expect(s.profile!.fullName, 'রহিম');
    expect(find.text('profile.saved'), findsOneWidget);
    expect(saveButton(t).onPressed, isNull, reason: 'saved: nothing changed any more');
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('an empty name shows an error and calls nothing', (t) async {
    final (r, _) = await pumpProfile(t);
    await t.enterText(find.byType(TextFormField), '   ');
    await t.pump();
    await t.tap(find.byKey(const ValueKey('profile-save')));
    await t.pumpAndSettle();
    expect(find.text('profile.nameRequired'), findsOneWidget);
    expect(r.log, isEmpty);
  });

  testWidgets('picking a photo previews it with a loader, uploads, then calls the RPC with the URL', (t) async {
    final remote = FakeRemote()..uploadGate = Completer<void>();
    PhotoSource? asked;
    final (r, s) = await pumpProfile(t, remote: remote, picker: (src) async {
      asked = src;
      return _png;
    });
    await t.tap(find.byKey(const ValueKey('profile-avatar')));
    await t.pumpAndSettle();
    expect(find.text('profile.gallery'), findsOneWidget);
    expect(find.text('profile.camera'), findsOneWidget);
    expect(find.text('profile.removePhoto'), findsNothing, reason: 'no photo yet');
    await t.tap(find.byKey(const ValueKey('photo-gallery')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(asked, PhotoSource.gallery);
    expect(find.byType(AppLoader), findsOneWidget, reason: 'upload in progress');
    expect(find.byKey(const ValueKey('avatar-photo')), findsOneWidget, reason: 'local preview shows at once');
    expect(r.log, ['upload u1/1765000000000.jpg']);

    r.uploadGate!.complete();
    await t.pumpAndSettle();
    expect(r.log, ['upload u1/1765000000000.jpg', 'rpc']);
    expect(r.rpcArgs.single, ('করিম হোসেন', '${_base}u1/1765000000000.jpg'));
    expect(s.profile!.avatarUrl, '${_base}u1/1765000000000.jpg');
    expect(find.byType(AppLoader), findsNothing);
    expect(find.text('profile.photoSaved'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('remove photo calls the RPC with null', (t) async {
    final (r, s) = await pumpProfile(t, avatar: '${_base}u1/1.jpg');
    await t.tap(find.byKey(const ValueKey('profile-avatar')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('photo-remove')));
    await t.pumpAndSettle();
    expect(r.rpcArgs.single, ('করিম হোসেন', null));
    expect(r.log, ['rpc', 'remove u1/1.jpg']);
    expect(s.profile!.avatarUrl, isNull);
    expect(find.text('profile.photoRemoved'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('a failed upload shows the error toast and drops the preview', (t) async {
    final remote = FakeRemote()..rpcError = const PostgrestException(message: 'x', hint: 'INVALID_AVATAR');
    await pumpProfile(t, remote: remote, picker: (_) async => _png);
    await t.tap(find.byKey(const ValueKey('profile-avatar')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('photo-camera')));
    await t.pumpAndSettle();
    expect(find.text('errors.hint.INVALID_AVATAR'), findsOneWidget);
    expect(find.byKey(const ValueKey('avatar-photo')), findsNothing);
    await t.pump(const Duration(seconds: 5));
  });

  group('UserAvatar', () {
    Widget host(Widget child) => MaterialApp(theme: buildTheme(), home: Scaffold(body: Center(child: child)));

    testWidgets('no photo: the initial on a primary circle', (t) async {
      await t.pumpWidget(host(const UserAvatar(name: 'রহিম', size: 40)));
      expect(find.text('র'), findsOneWidget);
      expect(find.byKey(const ValueKey('avatar-photo')), findsNothing);
      final box = t.widget<Container>(find.byKey(const ValueKey('avatar-initial')));
      expect(box.color, buildTheme().extension<AppPalette>()!.primary);
    });

    testWidgets('a photo that fails to load falls back to the initial', (t) async {
      await t.pumpWidget(host(const UserAvatar(url: 'https://x.invalid/a.jpg', name: 'Karim', size: 40)));
      await t.pumpAndSettle();
      expect(find.text('K'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });

  testWidgets('account sheet: profile row and header both close the sheet and open /profile', (t) async {
    for (final key in ['account-profile', 'account-header']) {
      final s = TestSession(prof());
      final router = GoRouter(routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => Scaffold(
            body: Builder(
              builder: (ctx) => TextButton(
                onPressed: () => showAppSheet<void>(ctx,
                    builder: (_) => AccountSheet(onLogout: () async {}, onOpenProfile: () => ctx.push('/profile'))),
                child: const Text('open'),
              ),
            ),
          ),
        ),
        GoRoute(path: '/profile', builder: (_, _) => const Scaffold(body: Text('PROFILE'))),
      ]);
      await t.pumpWidget(ProviderScope(
        key: UniqueKey(),
        overrides: [sessionProvider.overrideWithValue(s)],
        child: MaterialApp.router(theme: buildTheme(), routerConfig: router),
      ));
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      expect(find.text('profile.view'), findsOneWidget);
      await t.tap(find.byKey(ValueKey(key)));
      await t.pumpAndSettle();
      expect(find.byType(AccountSheet), findsNothing, reason: key);
      expect(find.text('PROFILE'), findsOneWidget, reason: key);
    }
  });
}
