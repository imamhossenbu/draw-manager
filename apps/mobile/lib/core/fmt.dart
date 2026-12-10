const _bnDigitList = ['০', '১', '২', '৩', '৪', '৫', '৬', '৭', '৮', '৯'];

const _bnWeekdays = ['সোমবার', 'মঙ্গলবার', 'বুধবার', 'বৃহস্পতিবার', 'শুক্রবার', 'শনিবার', 'রবিবার'];
const _enWeekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _bnMonths = [
  'জানুয়ারি', 'ফেব্রুয়ারি', 'মার্চ', 'এপ্রিল', 'মে', 'জুন',
  'জুলাই', 'আগস্ট', 'সেপ্টেম্বর', 'অক্টোবর', 'নভেম্বর', 'ডিসেম্বর',
];
const _enMonths = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

/// Replaces Latin digits with Bangla digits.
String bnDigits(String s) =>
    s.replaceAllMapped(RegExp(r'[0-9]'), (m) => _bnDigitList[int.parse(m[0]!)]);

String _digits(String s, bool bangla) => bangla ? bnDigits(s) : s;

/// South-Asian grouping: 1250000 -> "12,50,000".
String _group(int n) {
  final s = n.abs().toString();
  final String out;
  if (s.length <= 3) {
    out = s;
  } else {
    var rest = s.substring(0, s.length - 3);
    final parts = <String>[];
    while (rest.length > 2) {
      parts.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) parts.insert(0, rest);
    out = '${parts.join(',')},${s.substring(s.length - 3)}';
  }
  return n < 0 ? '-$out' : out;
}

/// 60000 -> "৬০,০০০ ৳" (or "60,000 ৳"); 1250000 -> "১২,৫০,০০০ ৳".
String money(int taka, {required bool bangla}) => '${_digits(_group(taka), bangla)} ৳';

/// "+8801812990011" -> "০১৮১২-৯৯০০১১" (or "01812-990011").
String displayPhone(String normalized, {required bool bangla}) {
  var d = normalized.replaceAll(RegExp(r'[^0-9]'), '');
  if (d.startsWith('88')) d = d.substring(2);
  final s = d.length > 5 ? '${d.substring(0, 5)}-${d.substring(5)}' : d;
  return _digits(s, bangla);
}

/// DateTime(2027, 1, 10) -> "১০ জানুয়ারি, রবিবার" / "10 January, Sunday".
String dateLong(DateTime d, {required bool bangla}) {
  final month = (bangla ? _bnMonths : _enMonths)[d.month - 1];
  final day = (bangla ? _bnWeekdays : _enWeekdays)[d.weekday - 1];
  return '${_digits('${d.day}', bangla)} $month, $day';
}

/// DateTime(2027, 1, 10) -> "জানুয়ারি ২০২৭" / "January 2027".
String monthYear(DateTime d, {required bool bangla}) =>
    '${(bangla ? _bnMonths : _enMonths)[d.month - 1]} ${_digits('${d.year}', bangla)}';

/// Time left from [from] to [to]; all zero when [to] is not after [from].
({int days, int hours, int minutes}) countdown(DateTime from, DateTime to) {
  final m = to.difference(from).inMinutes;
  if (m <= 0) return (days: 0, hours: 0, minutes: 0);
  return (days: m ~/ 1440, hours: (m % 1440) ~/ 60, minutes: m % 60);
}
