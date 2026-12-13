import { bnDigits } from '@/lib/format';

/** +8801812990011 / 8801812990011 / 01812990011 -> ০১৮১২৯৯০০১১ */
export function localPhone(p: string): string {
  const d = p.replace(/[^0-9]/g, '');
  return bnDigits(d.startsWith('88') ? d.slice(2) : d);
}

export const phoneOrDash = (p: string | null) => (p ? localPhone(p) : '—');
