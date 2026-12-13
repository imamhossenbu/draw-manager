import type { ReactNode } from 'react';
import { cn } from './cn';

/** Small neutral label (counts, kinds, codes). Use StatusBadge for state. */
export function Badge({
  tone = 'neutral',
  className,
  children,
}: {
  tone?: 'neutral' | 'teal';
  className?: string;
  children: ReactNode;
}) {
  return (
    <span
      className={cn(
        'inline-flex h-6 items-center rounded-md px-2 text-xs font-medium tabular-nums whitespace-nowrap',
        tone === 'teal' ? 'bg-band text-teal-dark' : 'bg-bg text-muted ring-1 ring-line ring-inset',
        className,
      )}
    >
      {children}
    </span>
  );
}
