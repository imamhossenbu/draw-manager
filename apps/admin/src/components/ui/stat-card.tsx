import type { ReactNode } from 'react';
import { bnDigits } from '@/lib/format';
import { Skeleton } from './skeleton';

export function StatCard({
  label,
  value,
  hint,
  loading = false,
}: {
  label: string;
  /** Numbers are shown in Bangla digits; pass a string for preformatted values (e.g. money()). */
  value: ReactNode;
  hint?: ReactNode;
  loading?: boolean;
}) {
  return (
    <div className="rounded-xl border border-line bg-white px-5 py-4 shadow-[0_1px_2px_rgb(15_42_40/0.04)]">
      <p className="text-sm text-soft">{label}</p>
      {loading ? (
        <Skeleton className="mt-2 h-8 w-20" />
      ) : (
        <p className="mt-1 text-[28px] leading-9 font-semibold tracking-tight text-ink tabular-nums">
          {typeof value === 'number' ? bnDigits(value.toLocaleString('en-IN')) : value}
        </p>
      )}
      {hint && <p className="mt-1 text-[13px] text-soft">{hint}</p>}
    </div>
  );
}
