const BN = '০১২৩৪৫৬৭৮৯';

/** Same rule as apps/mobile/lib/core/phone.dart (plus a bare 10-digit 1XXXXXXXXX). Returns +8801XXXXXXXXX or null. */
export function normalizePhone(input: string): string | null {
  const latin = [...input].map((c) => (BN.includes(c) ? String(BN.indexOf(c)) : c)).join('');
  let d = latin.replace(/[^0-9]/g, '');
  if (d.startsWith('88')) d = d.slice(2);
  if (/^1[3-9][0-9]{8}$/.test(d)) d = `0${d}`;
  if (!/^01[3-9][0-9]{8}$/.test(d)) return null;
  return `+88${d}`;
}

/** Hidden login email for a normalized phone. */
export function phoneToEmail(phone: string): string {
  return `${phone.replace('+', '')}@phone.drawmanager.app`;
}
