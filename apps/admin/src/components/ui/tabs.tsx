'use client';

import { motion, useReducedMotion } from 'motion/react';
import { useId, useRef, type KeyboardEvent } from 'react';
import { bnDigits } from '@/lib/format';
import { cn } from './cn';

export interface TabItem {
  value: string;
  label: string;
  count?: number;
}

export interface TabsProps {
  items: TabItem[];
  value: string;
  onChange: (value: string) => void;
  label?: string;
  className?: string;
}

/** Tab strip only; the page renders the active panel itself. */
export function Tabs({ items, value, onChange, label, className }: TabsProps) {
  const reduce = useReducedMotion();
  const id = useId();
  const refs = useRef<Array<HTMLButtonElement | null>>([]);

  function onKey(e: KeyboardEvent, i: number) {
    let next = -1;
    if (e.key === 'ArrowRight') next = (i + 1) % items.length;
    else if (e.key === 'ArrowLeft') next = (i - 1 + items.length) % items.length;
    else if (e.key === 'Home') next = 0;
    else if (e.key === 'End') next = items.length - 1;
    if (next < 0) return;
    e.preventDefault();
    onChange(items[next].value);
    refs.current[next]?.focus();
  }

  return (
    <div role="tablist" aria-label={label} className={cn('flex gap-1 overflow-x-auto border-b border-line', className)}>
      {items.map((t, i) => {
        const active = t.value === value;
        return (
          <button
            key={t.value}
            ref={(el) => {
              refs.current[i] = el;
            }}
            type="button"
            role="tab"
            aria-selected={active}
            tabIndex={active ? 0 : -1}
            onClick={() => onChange(t.value)}
            onKeyDown={(e) => onKey(e, i)}
            className={cn(
              'relative flex h-11 shrink-0 items-center gap-2 rounded-t-md px-3 text-sm font-medium whitespace-nowrap transition-colors outline-none',
              'focus-visible:bg-band/60',
              active ? 'text-teal-dark' : 'text-soft hover:text-ink',
            )}
          >
            {t.label}
            {t.count !== undefined && (
              <span
                className={cn(
                  'rounded-full px-1.5 text-xs leading-5 tabular-nums',
                  active ? 'bg-band text-teal-dark' : 'bg-bg text-soft',
                )}
              >
                {bnDigits(t.count)}
              </span>
            )}
            {active && (
              <motion.span
                layoutId={reduce ? undefined : `${id}-tab-line`}
                transition={{ type: 'spring', stiffness: 500, damping: 40 }}
                className="absolute inset-x-2 -bottom-px h-0.5 rounded-full bg-teal"
                aria-hidden
              />
            )}
          </button>
        );
      })}
    </div>
  );
}
