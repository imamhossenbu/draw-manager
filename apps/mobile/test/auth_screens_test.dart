import 'dart:async';
import 'package:draw_manager/core/theme.dart';
import 'package:draw_manager/features/auth/auth_repository.dart';
import 'package:draw_manager/features/auth/auth_screens.dart';
import 'package:draw_manager/features/session/session_controller.dart';
import 'package:draw_manager/widgets/common.dart';
import 'package:draw_manager/widgets/lang_toggle.dart';
import 'package:draw_manager/widgets/theme_toggle.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MockClient extends Mock implements SupabaseClient {}

class MockAuth extends Mock implements GoTrueClient {}

class FakeRepo extends Mock implements AuthRepository {}

SessionController fakeSession({String? whatsapp}) {
  final client = MockClient();
  final auth = MockAuth();
  when(() => client.auth).thenReturn(auth);
  when(() => auth.onAuthStateChange).thenAnswer((_) => const Stream<AuthState>.empty());
  final s = SessionController(client);
  s.config = AppConfig(
      latestVersion: '1.0.0', minVersion: '1.0.0', softUpdate: false, maintenance: false, supportWhatsapp: whatsapp);
  return s;
}

Future<void> pump(WidgetTester t, Widget screen, {SessionController? session, AuthRepository? repo}) async {
  t.view.physicalSize = const Size(800, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [
      sessionProvider.overrideWithValue(session ?? fakeSession()),
      if (repo != null) authRepositoryProvider.overrideWithValue(repo),
    ],
    child: MaterialApp(theme: buildTheme(), home: screen),
  ));
  await t.pumpAndSettle();
}

// No EasyLocalization in these tests: `tr()` returns the key, so we look for keys.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Finder field(int i) => find.byType(TextFormField).at(i);

  testWidgets('signup shows mismatch and short-password errors', (t) async {
    final repo = FakeRepo();
    await pump(t, const SignupScreen(), repo: repo);
    await t.enterText(field(0), 'Karim');
    await t.enterText(field(1), '01712345678');
    await t.enterText(field(2), '12345'); // 5 chars
    await t.enterText(field(3), '12345');
    await t.tap(find.byType(FilledButton));
    await t.pumpAndSettle();
    expect(find.text('auth.signup.tooShort'), findsOneWidget);

    await t.enterText(field(2), 'secret1');
    await t.enterText(field(3), 'secret2');
    await t.tap(find.byType(FilledButton));
    await t.pumpAndSettle();
    expect(find.text('auth.signup.mismatch'), findsOneWidget);
    expect(find.text('auth.signup.tooShort'), findsNothing);
    verifyNever(() => repo.signUp(name: any(named: 'name'), phone: any(named: 'phone'), password: any(named: 'password')));
  });

  testWidgets('signup mismatch error clears as soon as the passwords match', (t) async {
    await pump(t, const SignupScreen(), repo: FakeRepo());
    await t.enterText(field(0), 'Karim');
    await t.enterText(field(1), '01712345678');
    await t.enterText(field(2), 'secret1');
    await t.enterText(field(3), 'secret2');
    await t.tap(find.byType(FilledButton));
    await t.pumpAndSettle();
    expect(find.text('auth.signup.mismatch'), findsOneWidget);

    await t.enterText(field(3), 'secret1'); // fix the confirm field
    await t.pump();
    expect(find.text('auth.signup.mismatch'), findsNothing);

    await t.enterText(field(2), 'secret9'); // break it from the password field
    await t.pump();
    expect(find.text('auth.signup.mismatch'), findsOneWidget);
    await t.enterText(field(2), 'secret1');
    await t.pump();
    expect(find.text('auth.signup.mismatch'), findsNothing);
  });

  testWidgets('must-change mismatch error clears as soon as the passwords match', (t) async {
    await pump(t, const MustChangePasswordScreen(), repo: FakeRepo());
    await t.enterText(field(0), 'secret1');
    await t.enterText(field(1), 'secret2');
    await t.tap(find.byType(FilledButton));
    await t.pumpAndSettle();
    expect(find.text('auth.signup.mismatch'), findsOneWidget);
    await t.enterText(field(1), 'secret1');
    await t.pump();
    expect(find.text('auth.signup.mismatch'), findsNothing);
  });

  testWidgets('before the first submit typing shows no mismatch error', (t) async {
    await pump(t, const SignupScreen(), repo: FakeRepo());
    await t.enterText(field(2), 'secret1');
    await t.enterText(field(3), 'secret2');
    await t.pump();
    expect(find.text('auth.signup.mismatch'), findsNothing);
  });

  testWidgets('forgot screen shows support WhatsApp when config has it', (t) async {
    await pump(t, const ForgotPasswordScreen(), session: fakeSession(whatsapp: '+8801700000000'));
    expect(find.text('auth.forgot.whatsapp'), findsOneWidget);
    expect(find.text('auth.forgot.noEmailBody'), findsOneWidget);
  });

  testWidgets('forgot screen hides WhatsApp when config has none', (t) async {
    await pump(t, const ForgotPasswordScreen());
    expect(find.text('auth.forgot.whatsapp'), findsNothing);
    expect(find.text('auth.forgot.noEmailBody'), findsOneWidget);
  });

  testWidgets('AppButton ignores a second tap while busy', (t) async {
    var calls = 0;
    final gate = Completer<void>();
    await pump(t, Scaffold(body: AppButton(label: 'Go', onPressed: () async {
      calls++;
      await gate.future;
    })));
    await t.tap(find.byType(FilledButton));
    await t.pump();
    await t.tap(find.byType(FilledButton), warnIfMissed: false);
    await t.pump();
    expect(calls, 1);
    gate.complete();
    await t.pumpAndSettle();
  });

  testWidgets('must-change-password screen blocks back and has logout', (t) async {
    await pump(t, const MustChangePasswordScreen());
    final pop = t.widget<PopScope>(find.byType(PopScope).first);
    expect(pop.canPop, isFalse);
    expect(find.text('auth.change.logout'), findsOneWidget);
  });

  testWidgets('login hero: toggles sit at the top and the title is visible', (t) async {
    await pump(t, const LoginScreen());
    expect(t.getTopLeft(find.byType(LangToggle)).dy, lessThan(120));
    expect(t.getTopLeft(find.byType(ThemeToggle)).dy, lessThan(120));
    expect(find.text('app.name'), findsOneWidget);
    // the card overlaps the hero below the tagline, not over it
    final tagline = t.getBottomLeft(find.text('auth.login.tagline')).dy;
    expect(t.getTopLeft(find.byType(AppField).first).dy, greaterThan(tagline));
  });

  for (final (name, pal) in [('light', AppPalette.light), ('dark', AppPalette.dark)]) {
    testWidgets('$name hero gradient', (t) async {
      t.view.physicalSize = const Size(800, 2400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(ProviderScope(
        overrides: [sessionProvider.overrideWithValue(fakeSession())],
        child: MaterialApp(theme: buildTheme(pal), home: const LoginScreen()),
      ));
      await t.pumpAndSettle();
      final hero = t.widget<Container>(find.byKey(const ValueKey('auth-hero')));
      final g = (hero.decoration! as BoxDecoration).gradient!;
      if (pal.isDark) {
        expect(g, isA<RadialGradient>());
      } else {
        // A clean teal diagonal that never fades to the light page background.
        expect(g, isA<LinearGradient>());
        expect(g.colors, const [Color(0xFF14B8A6), Color(0xFF0F766E)]);
        expect(g.colors, isNot(contains(pal.bg)));
        expect((g as LinearGradient).begin, Alignment.topLeft);
        expect(g.end, Alignment.bottomRight);
      }
    });
  }
}
