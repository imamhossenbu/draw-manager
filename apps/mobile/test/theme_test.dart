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
}
