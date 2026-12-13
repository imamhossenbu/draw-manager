'use client';

import { useId, type InputHTMLAttributes, type Ref } from 'react';
import { cn } from './cn';

export interface InputProps extends InputHTMLAttributes<HTMLInputElement> {
  label?: string;
  hint?: string;
  error?: string;
  ref?: Ref<HTMLInputElement>;
}

export const inputClass = (invalid = false) =>
  cn(
    'h-11 w-full rounded-lg border bg-white px-3 text-[15px] text-ink placeholder:text-soft/70',
    'transition-[border-color,box-shadow] duration-150 outline-none',
    'focus:border-teal focus:ring-3 focus:ring-teal/15',
    'disabled:cursor-not-allowed disabled:bg-bg disabled:text-soft',
    invalid ? 'border-bad focus:border-bad focus:ring-bad/15' : 'border-line hover:border-soft/40',
  );

export function Input({ label, hint, error, id, className, ...rest }: InputProps) {
  const auto = useId();
  const inputId = id ?? auto;
  const note = error ?? hint;
  const noteId = note ? `${inputId}-note` : undefined;
  return (
    <div className={cn('flex flex-col gap-1.5', className)}>
      {label && (
        <label htmlFor={inputId} className="text-sm font-medium text-ink">
          {label}
        </label>
      )}
      <input
        id={inputId}
        aria-invalid={error ? true : undefined}
        aria-describedby={noteId}
        className={inputClass(Boolean(error))}
        {...rest}
      />
      {note && (
        <p id={noteId} className={cn('text-[13px]', error ? 'text-bad' : 'text-soft')}>
          {note}
        </p>
      )}
    </div>
  );
}
