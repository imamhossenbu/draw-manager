'use client';

import { Button, Select } from '@/components/ui';
import { bnDigits } from '@/lib/format';

const MONTHS = [
  'জানুয়ারি', 'ফেব্রুয়ারি', 'মার্চ', 'এপ্রিল', 'মে', 'জুন',
  'জুলাই', 'আগস্ট', 'সেপ্টেম্বর', 'অক্টোবর', 'নভেম্বর', 'ডিসেম্বর',
];
const pad = (n: number) => String(n).padStart(2, '0');
const daysIn = (y: number, m: number) => new Date(Date.UTC(y, m, 0)).getUTCDate();
const range = (a: number, b: number) => Array.from({ length: b - a + 1 }, (_, i) => a + i);
const opts = (ns: number[], fmt: (n: number) => string = (n) => bnDigits(n)) => ns.map((n) => ({ value: String(n), label: fmt(n) }));

function dhakaToday(): string {
  return new Date(Date.now() + 6 * 3600_000).toISOString().slice(0, 10);
}

/** A date ('yyyy-MM-dd', Dhaka) from our own Selects; '' means no date. */
export function DatePicker({ label, value, onChange }: { label: string; value: string; onChange: (v: string) => void }) {
  if (!value) {
    return (
      <div className="flex flex-col gap-1.5">
        <span className="text-sm font-medium text-ink">{label}</span>
        <Button variant="secondary" onClick={() => onChange(dhakaToday())} className="justify-start font-normal text-soft">
          তারিখ বাছুন
        </Button>
      </div>
    );
  }
  const [y, m, d] = value.split('-').map(Number);
  const set = (patch: Partial<{ y: number; m: number; d: number }>) => {
    const n = { y, m, d, ...patch };
    n.d = Math.min(n.d, daysIn(n.y, n.m));
    onChange(`${n.y}-${pad(n.m)}-${pad(n.d)}`);
  };
  const thisYear = Number(dhakaToday().slice(0, 4));
  const years = range(Math.min(thisYear - 3, y), Math.max(thisYear, y));
  const num = (fn: (n: number) => void) => (v: string) => fn(Number(v));
  return (
    <div role="group" aria-label={label} className="flex flex-col gap-1.5">
      <span className="flex items-center justify-between text-sm font-medium text-ink">
        {label}
        <button type="button" onClick={() => onChange('')} className="text-[13px] font-normal text-teal-dark hover:underline">
          মুছুন
        </button>
      </span>
      <div className="grid grid-cols-[4.5rem_1fr_5.5rem] gap-1.5">
        <Select label={`${label}: দিন`} hideLabel value={String(d)} onChange={num((v) => set({ d: v }))} options={opts(range(1, daysIn(y, m)))} />
        <Select label={`${label}: মাস`} hideLabel value={String(m)} onChange={num((v) => set({ m: v }))} options={opts(range(1, 12), (n) => MONTHS[n - 1])} />
        <Select label={`${label}: বছর`} hideLabel value={String(y)} onChange={num((v) => set({ y: v }))} options={opts(years)} />
      </div>
    </div>
  );
}
