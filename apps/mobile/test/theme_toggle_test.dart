import 'package:draw_manager/core/surfaces.dart';
import 'package:draw_manager/core/theme.dart';
import 'package:draw_manager/core/theme_mode.dart';
import 'package:draw_manager/widgets/common.dart';
import 'package:draw_manager/widgets/theme_toggle.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Brightness? _seen;

Future<void> _pump(WidgetTester t, ThemeMode initial) => t.pumpWidget(ProviderScope(
      overrides: [initialThemeModeProvider.overrideWithValue(initial)],
      child: Consumer(
        builder: (_, ref, _) => MaterialApp(
          theme: buildTheme(AppPalette.light),
          darkTheme: buildTheme(AppPalette.dark),
          themeMode: ref.watch(themeModeProvider),
          home: Scaffold(
            body: Builder(builder: (context) {
              _seen = Theme.of(context).brightness;
              return const Center(child: ThemeToggle());
            }),
          ),
        ),
      ),
    ));

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('tapping switches dark -> light -> dark and saves each choice', (t) async {
    await _pump(t, ThemeMode.dark);
    expect(_seen, Brightness.dark);
    expect(find.byIcon(Icons.light_mode_rounded), findsOneWidget);
    expect(find.bySemanticsLabel('theme.toLight'), findsOneWidget);

    await t.tap(find.byType(ThemeToggle));
    await t.pumpAndSettle();
    expect(_seen, Brightness.light);
    expect(find.byIcon(Icons.dark_mode_rounded), findsOneWidget);
    expect(find.bySemanticsLabel('theme.toDark'), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getString(kThemeModeKey), 'light');

    await t.tap(find.byType(ThemeToggle));
    await t.pumpAndSettle();
    expect(_seen, Brightness.dark);
    expect((await SharedPreferences.getInstance()).getString(kThemeModeKey), 'dark');
  });

  testWidgets('from system mode the first tap picks the opposite of what is shown', (t) async {
    t.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(t.platformDispatcher.clearPlatformBrightnessTestValue);
    await _pump(t, ThemeMode.system);
    expect(_seen, Brightness.light);
    await t.tap(find.byType(ThemeToggle));
    await t.pumpAndSettle();
    expect(_seen, Brightness.dark);
    expect((await SharedPreferences.getInstance()).getString(kThemeModeKey), 'dark');
  });

  test('loadThemeMode reads the saved choice, system by default', () async {
    expect(await loadThemeMode(), ThemeMode.system);
    SharedPreferences.setMockInitialValues({kThemeModeKey: 'light'});
    expect(await loadThemeMode(), ThemeMode.light);
    SharedPreferences.setMockInitialValues({kThemeModeKey: 'dark'});
    expect(await loadThemeMode(), ThemeMode.dark);
  });

  for (final (name, p) in [('light', AppPalette.light), ('dark', AppPalette.dark)]) {
    testWidgets('$name theme: the card decoration and field fill come from the $name palette', (t) async {
      final ctl = TextEditingController();
      addTearDown(ctl.dispose);
      await t.pumpWidget(MaterialApp(
        theme: buildTheme(p),
        home: Scaffold(
          body: Column(children: [
            const SoftCard(child: Text('x')),
            AppField(controller: ctl, label: 'Name'),
          ]),
        ),
      ));
      final box = t.widget<Container>(find.descendant(of: find.byType(SoftCard), matching: find.byType(Container)));
      final deco = box.decoration! as BoxDecoration;
      expect((deco.gradient! as LinearGradient).colors, [p.cardTop, p.cardBottom]);
      expect(deco.boxShadow, p.cardShadow);
      final hi = t.widget<CustomPaint>(find.descendant(of: find.byType(SoftCard), matching: find.byType(CustomPaint)));
      expect((hi.foregroundPainter! as CardHighlightPainter).highlight, p.topHighlight);
      final border = t.widget<InputDecorator>(find.byType(InputDecorator)).decoration.border! as SoftFieldBorder;
      expect(border.fill, p.fieldFill);
      expect(border.shadow, p.insetShadow);
      if (p == AppPalette.light) {
        expect((deco.gradient! as LinearGradient).colors, const [Color(0xFFFFFFFF), Color(0xFFF8FAFD)]);
      }
    });
  }
}
