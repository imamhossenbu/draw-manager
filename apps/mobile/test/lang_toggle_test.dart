import 'dart:convert';

import 'package:draw_manager/core/fmt.dart';
import 'package:draw_manager/core/theme.dart';
import 'package:draw_manager/features/auth/auth_screens.dart';
import 'package:draw_manager/features/session/session_controller.dart';
import 'package:draw_manager/widgets/lang_toggle.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_screens_test.dart' show fakeSession;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('LangToggle switches the visible text to English and back', (t) async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
    t.view.physicalSize = const Size(800, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);

    await t.pumpWidget(EasyLocalization(
      supportedLocales: const [Locale('bn'), Locale('en')],
      path: 'assets/translations',
      startLocale: const Locale('bn'),
      fallbackLocale: const Locale('bn'),
      saveLocale: true,
      child: Builder(
        builder: (context) => ProviderScope(
          overrides: [sessionProvider.overrideWithValue(fakeSession())],
          child: MaterialApp(
            theme: buildTheme(),
            locale: context.locale,
            supportedLocales: context.supportedLocales,
            localizationsDelegates: context.localizationDelegates,
            home: const LoginScreen(),
          ),
        ),
      ),
    ));
    await t.pumpAndSettle();

    final bnTagline = (await _tr('bn', 'auth.login.tagline'));
    final enTagline = (await _tr('en', 'auth.login.tagline'));
    expect(find.text(bnTagline), findsOneWidget);
    expect(find.byType(LangToggle), findsOneWidget);

    final pill = find.byKey(const ValueKey('lang-pill'));
    final bnX = t.getRect(pill).left;
    expect(t.getRect(pill).center.dx, closeTo(t.getCenter(find.text('বাং')).dx, 1));

    await t.tap(find.text('EN'));
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 1));
    expect(t.getRect(pill).left, greaterThan(bnX), reason: 'the selected pill slid to EN');
    expect(t.getRect(pill).center.dx, closeTo(t.getCenter(find.text('EN')).dx, 1));
    expect(find.text(enTagline), findsOneWidget);
    expect(find.text(bnTagline), findsNothing);

    await t.tap(find.text('বাং'));
    await t.pumpAndSettle();
    expect(find.text(bnTagline), findsOneWidget);
  });

  test('fmt gives Latin digits for en', () {
    expect(money(60000, bangla: false), '60,000 ৳');
    expect(displayPhone('+8801812990011', bangla: false), '01812-990011');
    expect(dateLong(DateTime(2027, 1, 10), bangla: false), '10 January, Sunday');
    expect(monthYear(DateTime(2027, 1, 10), bangla: false), 'January 2027');
    expect(monthYear(DateTime(2027, 1, 10), bangla: true), 'জানুয়ারি ২০২৭');
  });
}

Future<String> _tr(String lang, String key) async {
  final json = await rootBundle.loadString('assets/translations/$lang.json');
  dynamic m = jsonDecode(json);
  for (final p in key.split('.')) {
    m = m[p];
  }
  return m as String;
}
