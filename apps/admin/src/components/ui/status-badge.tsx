import type { ReactNode } from 'react';
import { cn } from './cn';

export type StatusTone = 'green' | 'amber' | 'red' | 'gray';

const TONES: Record<StatusTone, { pill: string; dot: string }> = {
  green: { pill: 'bg-ok/10 text-ok', dot: 'bg-ok' },
  amber: { pill: 'bg-warn/10 text-warn', dot: 'bg-warn' },
  red: { pill: 'bg-bad/10 text-bad', dot: 'bg-bad' },
  gray: { pill: 'bg-neutral/10 text-neutral', dot: 'bg-neutral' },
};

export function StatusBadge({ tone, children, className }: { tone: StatusTone; children: ReactNode; className?: string }) {
  const t = TONES[tone];
  return (
    <span
      className={cn(
        'inline-flex h-6 items-center gap-1.5 rounded-full pr-2.5 pl-2 text-xs font-medium whitespace-nowrap',
        t.pill,
        className,
      )}
    >
      <span className={cn('size-1.5 rounded-full', t.dot)} aria-hidden />
      {children}
    </span>
  );
}
