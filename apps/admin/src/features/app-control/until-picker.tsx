'use client';

import { Button, Select } from '@/components/ui';
import { bnDigits, fmtDateTime } from '@/lib/format';

const OFFSET_MS = 6 * 3600_000; // Asia/Dhaka, no DST
const MONTHS = [
  'জানুয়ারি', 'ফেব্রুয়ারি', 'মার্চ', 'এপ্রিল', 'মে', 'জুন',
  'জুলাই', 'আগস্ট', 'সেপ্টেম্বর', 'অক্টোবর', 'নভেম্বর', 'ডিসেম্বর',
];

interface P { y: number; m: number; d: number; h: number; min: number }

function toParts(iso: string): P {
  const t = new Date(new Date(iso).getTime() + OFFSET_MS);
  return { y: t.getUTCFullYear(), m: t.getUTCMonth() + 1, d: t.getUTCDate(), h: t.getUTCHours(), min: t.getUTCMinutes() };
}

const pad = (n: number) => String(n).padStart(2, '0');
const daysIn = (y: number, m: number) => new Date(Date.UTC(y, m, 0)).getUTCDate();

function toIso(p: P): string {
  return new Date(`${p.y}-${pad(p.m)}-${pad(p.d)}T${pad(p.h)}:${pad(p.min)}:00+06:00`).toISOString();
}

const range = (from: number, to: number, step = 1) => {
  const out: number[] = [];
  for (let i = from; i <= to; i += step) out.push(i);
  return out;
};
const opts = (ns: number[], fmt: (n: number) => string = (n) => bnDigits(n)) =>
  ns.map((n) => ({ value: String(n), label: fmt(n) }));

/** Date and time in Asia/Dhaka made of our own Selects; value is an ISO timestamp or null (no end time). */
export function UntilPicker({ value, onChange }: { value: string | null; onChange: (iso: string | null) => void }) {
  if (!value) {
    return (
      <Button
        variant="secondary"
        onClick={() => {
          const p = toParts(new Date(Date.now() + 3600_000).toISOString());
          onChange(toIso({ ...p, min: 0 }));
        }}
      >
        সময় ঠিক করুন
      </Button>
    );
  }
  const p = toParts(value);
  const set = (patch: Partial<P>) => {
    const next = { ...p, ...patch };
    next.d = Math.min(next.d, daysIn(next.y, next.m));
    onChange(toIso(next));
  };
  const thisYear = toParts(new Date().toISOString()).y;
  const years = range(Math.min(thisYear, p.y), Math.max(thisYear + 3, p.y));
  const minutes = Array.from(new Set([...range(0, 55, 5), p.min])).sort((a, b) => a - b);
  const num = (fn: (n: number) => void) => (v: string) => fn(Number(v));

  return (
    <div className="flex flex-col gap-3">
      <div className="grid grid-cols-3 gap-2 sm:max-w-md">
        <Select label="দিন" value={String(p.d)} onChange={num((d) => set({ d }))} options={opts(range(1, daysIn(p.y, p.m)))} />
        <Select label="মাস" value={String(p.m)} onChange={num((m) => set({ m }))} options={opts(range(1, 12), (n) => MONTHS[n - 1])} />
        <Select label="বছর" value={String(p.y)} onChange={num((y) => set({ y }))} options={opts(years)} />
      </div>
      <div className="grid grid-cols-2 gap-2 sm:max-w-[16rem]">
        <Select label="ঘণ্টা" value={String(p.h)} onChange={num((h) => set({ h }))} options={opts(range(0, 23), (n) => bnDigits(pad(n)))} />
        <Select label="মিনিট" value={String(p.min)} onChange={num((min) => set({ min }))} options={opts(minutes, (n) => bnDigits(pad(n)))} />
      </div>
      <div className="flex flex-wrap items-center gap-3">
        <span className="text-sm text-muted">{fmtDateTime(value)}</span>
        <Button variant="ghost" size="sm" onClick={() => onChange(null)}>
          মুছুন
        </Button>
      </div>
    </div>
  );
}
