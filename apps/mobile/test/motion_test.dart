import 'package:draw_manager/core/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('tokens', () {
    expect(MotionTokens.fast, const Duration(milliseconds: 150));
    expect(MotionTokens.normal, const Duration(milliseconds: 250));
    expect(MotionTokens.slow, const Duration(milliseconds: 400));
    expect(MotionTokens.staggerStep, const Duration(milliseconds: 45));
    const m = Motion();
    expect(m.staggerDelay(0), Duration.zero);
    expect(m.staggerDelay(3), const Duration(milliseconds: 135));
    expect(m.staggerDelay(7), const Duration(milliseconds: 315));
    expect(m.staggerDelay(20), m.staggerDelay(7), reason: 'capped at the 8th item');
  });

  testWidgets('with disableAnimations every duration is zero', (t) async {
    late Motion m;
    await t.pumpWidget(MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: Builder(builder: (c) {
        m = Motion.of(c);
        return const SizedBox();
      }),
    ));
    expect(m.reduced, isTrue);
    for (final d in [m.fast, m.normal, m.slow, m.page, m.theme, m.staggerStep, m.staggerDelay(5), m.staggerTotal]) {
      expect(d, Duration.zero);
    }
  });

  testWidgets('without disableAnimations the tokens are used', (t) async {
    late Motion m;
    await t.pumpWidget(Builder(builder: (c) {
      m = Motion.of(c);
      return const SizedBox();
    }));
    expect(m.reduced, isFalse);
    expect(m.normal, MotionTokens.normal);
  });

  testWidgets('appPage returns a CustomTransitionPage; push rises, fade-through only fades', (t) async {
    final pages = <Page<void>>[];
    final router = GoRouter(initialLocation: '/a', routes: [
      GoRoute(path: '/a', pageBuilder: (_, s) {
        final p = appPage(s, const Text('A'), motion: PageMotion.fadeThrough);
        pages.add(p);
        return p;
      }),
      GoRoute(path: '/b', pageBuilder: (_, s) {
        final p = appPage(s, const Text('B'));
        pages.add(p);
        return p;
      }),
    ]);
    addTearDown(router.dispose);
    await t.pumpWidget(MaterialApp.router(theme: buildTheme(), routerConfig: router));
    await t.pumpAndSettle();
    expect(pages.last, isA<CustomTransitionPage<void>>());
    expect((pages.last as CustomTransitionPage).transitionDuration, MotionTokens.page);

    router.push('/b');
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(pages.last, isA<CustomTransitionPage<void>>());
    expect(find.ancestor(of: find.text('B'), matching: find.byType(SlideTransition)), findsWidgets);
    await t.pumpAndSettle();
    expect(find.text('B'), findsOneWidget);

    router.pop();
    await t.pumpAndSettle();
    expect(find.text('A'), findsOneWidget);
    expect(find.text('B'), findsNothing);
  });

  testWidgets('reduced motion turns a push into a plain cross-fade', (t) async {
    await t.pumpWidget(MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: Builder(
        builder: (c) => Directionality(
          textDirection: TextDirection.ltr,
          child: pageTransition(c, const AlwaysStoppedAnimation(0.5), const Text('X')),
        ),
      ),
    ));
    expect(find.byType(SlideTransition), findsNothing);
    expect(find.byType(FadeTransition), findsOneWidget);
  });

  test('AppPalette.lerp interpolates every colour so a theme switch animates', () {
    const a = AppPalette.dark, b = AppPalette.light;
    final mid = a.lerp(b, 0.5);
    expect(mid.bg, Color.lerp(a.bg, b.bg, 0.5));
    expect(mid.primary, Color.lerp(a.primary, b.primary, 0.5));
    expect(mid.cardTop, Color.lerp(a.cardTop, b.cardTop, 0.5));
    expect(mid.cardShadow.length, 2);
    expect(a.lerp(b, 1).bg, b.bg);
    expect(a.lerp(b, 1).brightness, b.brightness);
    expect(a.lerp(b, 0).text, a.text);
  });

  testWidgets('a theme switch interpolates the palette (AnimatedTheme)', (t) async {
    Widget app(ThemeMode m) => MaterialApp(
          theme: buildTheme(AppPalette.light),
          darkTheme: buildTheme(AppPalette.dark),
          themeMode: m,
          themeAnimationDuration: MotionTokens.theme,
          home: Builder(builder: (c) => ColoredBox(color: c.palette.bg, child: const SizedBox.expand())),
        );
    Color bg() => t.widget<ColoredBox>(find.byType(ColoredBox).last).color;
    await t.pumpWidget(app(ThemeMode.dark));
    expect(bg(), AppPalette.dark.bg);
    await t.pumpWidget(app(ThemeMode.light));
    await t.pump(const Duration(milliseconds: 150));
    expect(bg(), isNot(AppPalette.dark.bg));
    expect(bg(), isNot(AppPalette.light.bg));
    await t.pumpAndSettle();
    expect(bg(), AppPalette.light.bg);
  });
}
