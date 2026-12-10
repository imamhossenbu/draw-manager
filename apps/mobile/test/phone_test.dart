import 'package:draw_manager/core/phone.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('different spellings normalize to the same number', () {
    for (final s in ['01712345678', '+8801712345678', '8801712345678', '০১৭১২৩৪৫৬৭৮', '+880 1712-345678']) {
      expect(normalizePhone(s), '+8801712345678', reason: s);
    }
  });
  test('invalid numbers give null', () {
    for (final s in ['', '0171234567', '01212345678', '017123456789', 'abc']) {
      expect(normalizePhone(s), isNull, reason: s);
    }
  });
  test('auth email has no plus', () {
    expect(authEmailFor('+8801712345678'), '8801712345678@phone.drawmanager.app');
  });
}
