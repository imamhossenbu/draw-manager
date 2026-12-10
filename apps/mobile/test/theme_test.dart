import 'package:draw_manager/core/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('theme uses design B1 colors', () {
    final t = buildTheme();
    expect(t.scaffoldBackgroundColor, const Color(0xFF0B0F1A));
    expect(t.colorScheme.primary, const Color(0xFF2DD4BF));
    expect(t.textTheme.bodyMedium!.fontFamily, 'NotoSansBengali');
  });

  test('no stock Material colours leak: cursor, selection, secondary, sheets, dialogs', () {
    final t = buildTheme();
    const primary = Color(0xFF2DD4BF);
    expect(t.textSelectionTheme.cursorColor, primary);
    expect(t.textSelectionTheme.selectionHandleColor, primary);
    expect(t.colorScheme.secondary, primary);
    expect(t.colorScheme.surfaceTint, Colors.transparent);
    expect(t.bottomSheetTheme.backgroundColor, const Color(0xFF121829));
    expect(t.dialogTheme.backgroundColor, const Color(0xFF121829));
    expect(t.progressIndicatorTheme.refreshBackgroundColor, const Color(0xFF1B2338));
  });
}
