'use client';

import { motion, useReducedMotion } from 'motion/react';
import { Check, ChevronDown } from 'lucide-react';
import { useEffect, useId, useRef, useState, type KeyboardEvent } from 'react';
import { cn } from './cn';

export interface SelectOption {
  value: string;
  label: string;
}

export interface SelectProps {
  value: string;
  onChange: (value: string) => void;
  options: SelectOption[];
  /** Accessible name; shown above the field unless hideLabel. */
  label: string;
  hideLabel?: boolean;
  placeholder?: string;
  disabled?: boolean;
  className?: string;
}

/** Select-only combobox (WAI-ARIA APG pattern): focus stays on the trigger. */
export function Select({
  value,
  onChange,
  options,
  label,
  hideLabel = false,
  placeholder = 'বাছাই করুন',
  disabled = false,
  className,
}: SelectProps) {
  const reduce = useReducedMotion();
  const id = useId();
  const labelId = `${id}-label`;
  const listId = `${id}-list`;
  const optId = (i: number) => `${id}-opt-${i}`;
  const root = useRef<HTMLDivElement>(null);
  const list = useRef<HTMLUListElement>(null);
  const [open, setOpen] = useState(false);
  const [active, setActive] = useState(0);

  const selectedIndex = options.findIndex((o) => o.value === value);
  const selected = selectedIndex >= 0 ? options[selectedIndex] : undefined;

  useEffect(() => {
    if (!open) return;
    function onDown(e: PointerEvent) {
      if (!root.current?.contains(e.target as Node)) setOpen(false);
    }
    document.addEventListener('pointerdown', onDown);
    return () => document.removeEventListener('pointerdown', onDown);
  }, [open]);

  useEffect(() => {
    if (open) list.current?.children[active]?.scrollIntoView?.({ block: 'nearest' });
  }, [open, active]);

  function openList() {
    setActive(Math.max(0, selectedIndex));
    setOpen(true);
  }

  function pick(i: number) {
    setOpen(false);
    if (options[i] && options[i].value !== value) onChange(options[i].value);
  }

  function onKey(e: KeyboardEvent) {
    const last = options.length - 1;
    if (!open) {
      if (['ArrowDown', 'ArrowUp', 'Enter', ' '].includes(e.key)) {
        e.preventDefault();
        openList();
      }
      return;
    }
    switch (e.key) {
      case 'ArrowDown':
        e.preventDefault();
        setActive((a) => Math.min(last, a + 1));
        break;
      case 'ArrowUp':
        e.preventDefault();
        setActive((a) => Math.max(0, a - 1));
        break;
      case 'Home':
        e.preventDefault();
        setActive(0);
        break;
      case 'End':
        e.preventDefault();
        setActive(last);
        break;
      case 'Enter':
      case ' ':
        e.preventDefault();
        pick(active);
        break;
      case 'Escape':
        e.preventDefault();
        e.stopPropagation(); // don't close a surrounding dialog
        setOpen(false);
        break;
      case 'Tab':
        setOpen(false);
        break;
    }
  }

  return (
    <div ref={root} className={cn('relative flex flex-col gap-1.5', className)}>
      <span id={labelId} className={cn('text-sm font-medium text-ink', hideLabel && 'sr-only')}>
        {label}
      </span>
      <button
        type="button"
        role="combobox"
        aria-labelledby={labelId}
        aria-haspopup="listbox"
        aria-expanded={open}
        aria-controls={listId}
        aria-activedescendant={open ? optId(active) : undefined}
        disabled={disabled}
        onClick={() => (open ? setOpen(false) : openList())}
        onKeyDown={onKey}
        className={cn(
          'flex h-11 w-full items-center justify-between gap-2 rounded-lg border bg-white pr-2.5 pl-3 text-left text-[15px]',
          'transition-[border-color,box-shadow] duration-150 outline-none',
          'focus-visible:border-teal focus-visible:ring-3 focus-visible:ring-teal/15',
          'disabled:cursor-not-allowed disabled:bg-bg disabled:text-soft',
          open ? 'border-teal ring-3 ring-teal/15' : 'border-line hover:border-soft/40',
        )}
      >
        <span className={cn('truncate', selected ? 'text-ink' : 'text-soft/70')}>{selected?.label ?? placeholder}</span>
        <ChevronDown
          className={cn('size-4 shrink-0 text-soft transition-transform duration-150', open && 'rotate-180')}
          aria-hidden
        />
      </button>
      {open && (
        <motion.ul
          ref={list}
          id={listId}
          role="listbox"
          aria-labelledby={labelId}
          initial={reduce ? false : { opacity: 0, y: -4 }}
          animate={{ opacity: 1, y: 0 }}
          transition={{ duration: 0.12 }}
          className="absolute top-full right-0 left-0 z-40 mt-1.5 max-h-64 min-w-full overflow-y-auto rounded-lg border border-line bg-white p-1 shadow-lg shadow-ink/5"
        >
          {options.map((o, i) => {
            const isSel = o.value === value;
            return (
              <li
                key={o.value}
                id={optId(i)}
                role="option"
                aria-selected={isSel}
                onPointerMove={() => setActive(i)}
                onClick={() => pick(i)}
                className={cn(
                  'flex min-h-10 cursor-pointer items-center justify-between gap-3 rounded-md px-2.5 text-[15px] pointer-coarse:min-h-11',
                  i === active ? 'bg-band text-ink' : 'text-muted',
                  isSel && 'font-medium text-teal-dark',
                )}
              >
                <span className="truncate">{o.label}</span>
                {isSel && <Check className="size-4 shrink-0 text-teal" aria-hidden />}
              </li>
            );
          })}
        </motion.ul>
      )}
    </div>
  );
}
