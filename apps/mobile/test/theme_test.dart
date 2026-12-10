import 'package:draw_manager/core/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('dark theme uses design B1 colors', () {
    final t = buildTheme();
    expect(t.brightness, Brightness.dark);
    expect(t.scaffoldBackgroundColor, const Color(0xFF0B0F1A));
    expect(t.colorScheme.primary, const Color(0xFF2DD4BF));
    expect(t.textTheme.bodyMedium!.fontFamily, 'NotoSansBengali');
    expect(t.extension<AppPalette>(), AppPalette.dark);
    expect(t.appBarTheme.systemOverlayStyle!.statusBarIconBrightness, Brightness.light);
  });

  test('light theme uses style B light colors', () {
    final t = buildTheme(AppPalette.light);
    expect(t.brightness, Brightness.light);
    expect(t.scaffoldBackgroundColor, const Color(0xFFF4F6FB));
    expect(t.colorScheme.primary, const Color(0xFF0D9488));
    expect(t.colorScheme.onPrimary, const Color(0xFFFFFFFF));
    expect(t.colorScheme.onSurface, const Color(0xFF0F172A));
    expect(t.colorScheme.error, const Color(0xFFDC2626));
    expect(t.textTheme.bodyMedium!.color, const Color(0xFF0F172A));
    expect(t.textTheme.bodyMedium!.fontFamily, 'NotoSansBengali');
    expect(t.extension<AppPalette>(), AppPalette.light);
    expect(AppPalette.light.topHighlight, isNull);
    expect(AppPalette.light.fieldFill, const Color(0xFFEEF1F7));
    expect(AppPalette.light.surface2, const Color(0xFFE9EDF5));
    expect(AppPalette.light.warning, const Color(0xFFB45309));
    final bars = t.appBarTheme.systemOverlayStyle!;
    expect(bars.statusBarIconBrightness, Brightness.dark);
    expect(bars.systemNavigationBarIconBrightness, Brightness.dark);
    expect(bars, isNot(SystemUiOverlayStyle.light));
  });

  for (final (name, p) in [('dark', AppPalette.dark), ('light', AppPalette.light)]) {
    test('$name: no stock Material colours leak: cursor, selection, secondary, sheets, dialogs', () {
      final t = buildTheme(p);
      expect(t.textSelectionTheme.cursorColor, p.primary);
      expect(t.textSelectionTheme.selectionHandleColor, p.primary);
      expect(t.colorScheme.secondary, p.primary);
      expect(t.colorScheme.surfaceTint, Colors.transparent);
      expect(t.bottomSheetTheme.backgroundColor, p.surface);
      expect(t.dialogTheme.backgroundColor, p.surface);
      expect(t.progressIndicatorTheme.refreshBackgroundColor, p.surface2);
    });
  }

  test('dark palette keeps the phase 1 values', () {
    const p = AppPalette.dark;
    expect(p.surface, const Color(0xFF121829));
    expect(p.surface2, const Color(0xFF1B2338));
    expect(p.fieldFill, const Color(0xFF161D30));
    expect(p.cardTop, const Color(0xFF1A2236));
    expect(p.topHighlight, isNotNull);
  });
}
