const _bn = '০১২৩৪৫৬৭৮৯';

/// Same rule as the server's `public.normalize_phone`. Returns `+8801XXXXXXXXX`, or null if invalid.
String? normalizePhone(String input) {
  final latin = input.split('').map((c) {
    final i = _bn.indexOf(c);
    return i >= 0 ? '$i' : c;
  }).join();
  var d = latin.replaceAll(RegExp(r'[^0-9]'), '');
  if (d.startsWith('88')) d = d.substring(2);
  if (!RegExp(r'^01[3-9][0-9]{8}$').hasMatch(d)) return null;
  return '+88$d';
}

/// Hidden login email for a normalized phone (no plus sign).
String authEmailFor(String normalizedPhone) =>
    '${normalizedPhone.replaceAll('+', '')}@phone.drawmanager.app';
