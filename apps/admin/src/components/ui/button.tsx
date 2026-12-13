'use client';

import { Loader2, type LucideIcon } from 'lucide-react';
import type { ButtonHTMLAttributes, Ref } from 'react';
import { cn } from './cn';

export type ButtonVariant = 'primary' | 'secondary' | 'ghost' | 'danger';
export type ButtonSize = 'sm' | 'md';

export interface ButtonProps extends ButtonHTMLAttributes<HTMLButtonElement> {
  variant?: ButtonVariant;
  size?: ButtonSize;
  loading?: boolean;
  icon?: LucideIcon;
  ref?: Ref<HTMLButtonElement>;
}

const VARIANTS: Record<ButtonVariant, string> = {
  primary: 'bg-teal text-white shadow-sm hover:bg-teal-dark active:bg-teal-dark',
  secondary: 'bg-white text-ink border border-line shadow-sm hover:bg-bg hover:border-soft/40',
  ghost: 'text-muted hover:bg-band hover:text-ink',
  danger: 'bg-bad text-white shadow-sm hover:bg-bad/90',
};

const SIZES: Record<ButtonSize, string> = {
  // sm stays compact on desktop but grows to a 44px target on touch screens.
  sm: 'h-9 px-3 text-sm gap-1.5 pointer-coarse:h-11',
  md: 'h-11 px-4 text-[15px] gap-2',
};

export const buttonClass = (variant: ButtonVariant = 'primary', size: ButtonSize = 'md') =>
  cn(
    'inline-flex shrink-0 select-none items-center justify-center rounded-lg font-medium whitespace-nowrap',
    'transition-colors duration-150 outline-none focus-visible:ring-2 focus-visible:ring-teal/40 focus-visible:ring-offset-1',
    'disabled:pointer-events-none disabled:opacity-50',
    VARIANTS[variant],
    SIZES[size],
  );

export function Button({
  variant = 'primary',
  size = 'md',
  loading = false,
  icon: Icon,
  className,
  disabled,
  children,
  type = 'button',
  ...rest
}: ButtonProps) {
  const iconSize = size === 'sm' ? 'size-4' : 'size-[18px]';
  return (
    <button
      type={type}
      disabled={disabled || loading}
      aria-busy={loading || undefined}
      className={cn(buttonClass(variant, size), className)}
      {...rest}
    >
      {loading ? (
        <Loader2 className={cn(iconSize, 'animate-spin')} aria-hidden />
      ) : (
        Icon && <Icon className={iconSize} aria-hidden strokeWidth={2} />
      )}
      {children}
    </button>
  );
}
