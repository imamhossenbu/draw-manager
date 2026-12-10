import 'package:draw_manager/core/fmt.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('money uses South-Asian grouping', () {
    expect(money(60000, bangla: true), '৬০,০০০ ৳');
    expect(money(1250000, bangla: true), '১২,৫০,০০০ ৳');
    expect(money(60000, bangla: false), '60,000 ৳');
    expect(money(0, bangla: true), '০ ৳');
    expect(money(999, bangla: false), '999 ৳');
    expect(money(-125000, bangla: false), '-1,25,000 ৳');
  });
  test('bnDigits', () => expect(bnDigits('a1,2'), 'a১,২'));
  test('displayPhone', () {
    expect(displayPhone('+8801812990011', bangla: true), '০১৮১২-৯৯০০১১');
    expect(displayPhone('+8801812990011', bangla: false), '01812-990011');
  });
  test('dateLong', () {
    expect(dateLong(DateTime(2027, 1, 10), bangla: true), '১০ জানুয়ারি, রবিবার');
    expect(dateLong(DateTime(2027, 1, 10), bangla: false), '10 January, Sunday');
    expect(dateLong(DateTime(2027, 12, 4), bangla: true), '৪ ডিসেম্বর, শনিবার');
  });
  test('countdown', () {
    expect(countdown(DateTime(2027, 1, 1, 10), DateTime(2027, 1, 13, 16, 40)),
        (days: 12, hours: 6, minutes: 40, seconds: 0));
    expect(countdown(DateTime(2027, 1, 1, 10, 0, 15), DateTime(2027, 1, 1, 11)),
        (days: 0, hours: 0, minutes: 59, seconds: 45));
    expect(countdown(DateTime(2027, 1, 2), DateTime(2027, 1, 1)), (days: 0, hours: 0, minutes: 0, seconds: 0));
  });

  test('dateShort', () {
    expect(dateShort(DateTime(2027, 1, 5), bangla: true), '৫ জানু');
    expect(dateShort(DateTime(2027, 1, 5), bangla: false), '5 Jan');
    expect(dateShort(DateTime(2027, 9, 20), bangla: true), '২০ সেপ্টে');
  });
  test('ordinal', () {
    const bn = ['১ম', '২য়', '৩য়', '৪র্থ', '১০ম', '১১তম', '২১তম'];
    const en = ['1st', '2nd', '3rd', '4th', '10th', '11th', '21st'];
    const ns = [1, 2, 3, 4, 10, 11, 21];
    for (var i = 0; i < ns.length; i++) {
      expect(ordinal(ns[i], bangla: true), bn[i]);
      expect(ordinal(ns[i], bangla: false), en[i]);
    }
    expect(ordinal(5, bangla: true), '৫ম');
  });
  test('timeAgo', () {
    final now = DateTime(2027, 1, 20, 12);
    expect(timeAgo(now.subtract(const Duration(seconds: 30)), now, bangla: true), 'এইমাত্র');
    expect(timeAgo(now.subtract(const Duration(minutes: 5)), now, bangla: true), '৫ মিনিট আগে');
    expect(timeAgo(now.subtract(const Duration(hours: 2)), now, bangla: true), '২ ঘণ্টা আগে');
    expect(timeAgo(now.subtract(const Duration(days: 3)), now, bangla: true), '৩ দিন আগে');
    expect(timeAgo(now.subtract(const Duration(days: 8)), now, bangla: true), '১২ জানু');
    expect(timeAgo(now.subtract(const Duration(minutes: 5)), now, bangla: false), '5 minutes ago');
    expect(timeAgo(now.subtract(const Duration(seconds: 30)), now, bangla: false), 'just now');
  });
}
