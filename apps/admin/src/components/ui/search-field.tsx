'use client';

import { Search, X } from 'lucide-react';
import { useEffect, useRef, useState } from 'react';
import { cn } from './cn';
import { inputClass } from './input';

export interface SearchFieldProps {
  value: string;
  /** Called 300ms after typing stops (immediately when cleared). */
  onChange: (value: string) => void;
  placeholder: string;
  className?: string;
}

export function SearchField({ value, onChange, placeholder, className }: SearchFieldProps) {
  const [text, setText] = useState(value);
  // Last value handed to onChange (or taken from the parent).
  const [emitted, setEmitted] = useState(value);
  const [prevValue, setPrevValue] = useState(value);
  if (value !== prevValue) {
    setPrevValue(value);
    // An echo of what we emitted is ignored, so a late echo can't drop newer
    // keystrokes. Anything else is a reset from the parent: follow it; the
    // debounce effect below then cancels any pending emit.
    if (value !== emitted) {
      setText(value);
      setEmitted(value);
    }
  }

  const latest = useRef(onChange);
  useEffect(() => {
    latest.current = onChange;
  });

  useEffect(() => {
    if (text === emitted) return;
    const t = setTimeout(() => {
      setEmitted(text);
      latest.current(text);
    }, 300);
    return () => clearTimeout(t);
  }, [text, emitted]);

  function clear() {
    setText('');
    setEmitted('');
    latest.current('');
  }

  return (
    <div className={cn('relative w-full sm:max-w-xs', className)}>
      <Search className="pointer-events-none absolute top-1/2 left-3 size-4 -translate-y-1/2 text-soft" aria-hidden />
      <input
        type="search"
        value={text}
        onChange={(e) => setText(e.target.value)}
        onKeyDown={(e) => {
          if (e.key === 'Escape' && text) {
            e.stopPropagation();
            clear();
          }
        }}
        placeholder={placeholder}
        aria-label={placeholder}
        className={cn(inputClass(), 'pr-10 pl-9 [&::-webkit-search-cancel-button]:hidden')}
      />
      {text && (
        <button
          type="button"
          onClick={clear}
          aria-label="খোঁজা মুছুন"
          className="absolute top-1/2 right-1 grid size-9 -translate-y-1/2 place-items-center rounded-md text-soft hover:bg-bg hover:text-ink"
        >
          <X className="size-4" aria-hidden />
        </button>
      )}
    </div>
  );
}
