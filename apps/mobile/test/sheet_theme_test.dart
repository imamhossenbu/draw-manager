import 'package:draw_manager/core/palette.dart';
import 'package:draw_manager/core/theme.dart';
import 'package:draw_manager/widgets/dialogs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('an open sheet repaints when the theme changes', (t) async {
    final mode = ValueNotifier(ThemeMode.dark);
    await t.pumpWidget(ValueListenableBuilder<ThemeMode>(
      valueListenable: mode,
      builder: (_, m, _) => MaterialApp(
        theme: buildTheme(AppPalette.light),
        darkTheme: buildTheme(),
        themeMode: m,
        home: Builder(
          builder: (c) => Center(
            child: GestureDetector(onTap: () => showAppSheet<void>(c, builder: (_) => const Text('in-sheet')), child: const Text('open')),
          ),
        ),
      ),
    ));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    Color sheetColor() {
      final box = t.widget<AnimatedContainer>(find.ancestor(of: find.text('in-sheet'), matching: find.byType(AnimatedContainer)).first);
      return (box.decoration! as BoxDecoration).color!;
    }

    expect(sheetColor(), AppPalette.dark.cardTop);
    mode.value = ThemeMode.light;
    await t.pumpAndSettle();
    expect(sheetColor(), AppPalette.light.cardTop);
  });
}
