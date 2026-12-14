const TZ = 'Asia/Dhaka';
const DIGITS = '০১২৩৪৫৬৭৮৯';
const MONTHS = [
  'জানুয়ারি', 'ফেব্রুয়ারি', 'মার্চ', 'এপ্রিল', 'মে', 'জুন',
  'জুলাই', 'আগস্ট', 'সেপ্টেম্বর', 'অক্টোবর', 'নভেম্বর', 'ডিসেম্বর',
];

export function bnDigits(v: number | string): string {
  return String(v).replace(/[0-9]/g, (c) => DIGITS[Number(c)]);
}

/** Bangla digits back to ASCII: "২.০.১" -> "2.0.1". */
export function enDigits(v: string): string {
  return v.replace(/[০-৯]/g, (c) => String(DIGITS.indexOf(c)));
}

/** South Asian grouping: 1250000 -> "৳১২,৫০,০০০" (same as the app). */
export function money(n: number): string {
  const r = Math.round(n);
  const s = String(Math.abs(r));
  let out = s;
  if (s.length > 3) {
    let rest = s.slice(0, -3);
    const parts: string[] = [];
    while (rest.length > 2) {
      parts.unshift(rest.slice(-2));
      rest = rest.slice(0, -2);
    }
    if (rest) parts.unshift(rest);
    out = `${parts.join(',')},${s.slice(-3)}`;
  }
  return `${r < 0 ? '-' : ''}৳${bnDigits(out)}`;
}

interface Parts { y: number; m: number; d: number; h: number; min: number }

const dtf = new Intl.DateTimeFormat('en-US', {
  timeZone: TZ, hourCycle: 'h23', year: 'numeric', month: 'numeric',
  day: 'numeric', hour: 'numeric', minute: 'numeric',
});

function dhakaParts(date: Date): Parts {
  const p: Record<string, number> = {};
  for (const x of dtf.formatToParts(date)) if (x.type !== 'literal') p[x.type] = Number(x.value);
  return { y: p.year, m: p.month, d: p.day, h: p.hour % 24, min: p.minute };
}

function dayText(p: Parts): string {
  return `${bnDigits(p.d)} ${MONTHS[p.m - 1]} ${bnDigits(p.y)}`;
}

/** '2026-12-13' (date only) or an ISO timestamp (shown in Asia/Dhaka). */
export function fmtDate(iso: string): string {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(iso);
  if (m) return dayText({ y: +m[1], m: +m[2], d: +m[3], h: 0, min: 0 });
  return dayText(dhakaParts(new Date(iso)));
}

function period(h: number): string {
  if (h < 4) return 'রাত';
  if (h < 6) return 'ভোর';
  if (h < 12) return 'সকাল';
  if (h < 15) return 'দুপুর';
  if (h < 18) return 'বিকাল';
  if (h < 20) return 'সন্ধ্যা';
  return 'রাত';
}

export function fmtDateTime(iso: string): string {
  const p = dhakaParts(new Date(iso));
  const h12 = p.h % 12 || 12;
  const mm = String(p.min).padStart(2, '0');
  return `${dayText(p)}, ${period(p.h)} ${bnDigits(h12)}:${bnDigits(mm)}`;
}

export function relTime(iso: string, now: Date = new Date()): string {
  const then = new Date(iso);
  const sec = Math.floor((now.getTime() - then.getTime()) / 1000);
  if (sec < 30) return 'এইমাত্র';
  if (sec < 3600) return `${bnDigits(Math.max(1, Math.floor(sec / 60)))} মিনিট আগে`;
  if (sec < 86400) return `${bnDigits(Math.floor(sec / 3600))} ঘণ্টা আগে`;
  if (sec < 30 * 86400) return `${bnDigits(Math.floor(sec / 86400))} দিন আগে`;
  return fmtDate(iso);
}
