import type { ReactNode } from 'react';
import { cn } from './cn';

export interface CardProps {
  title?: ReactNode;
  description?: ReactNode;
  actions?: ReactNode;
  /** 'danger' is the "বিপদ অঞ্চল" card at the bottom of detail pages. */
  tone?: 'default' | 'danger';
  /** Set false when the body is a table that runs edge to edge. */
  padded?: boolean;
  className?: string;
  children?: ReactNode;
}

export function Card({ title, description, actions, tone = 'default', padded = true, className, children }: CardProps) {
  const hasHeader = Boolean(title || description || actions);
  return (
    <section
      className={cn(
        'rounded-xl border bg-white shadow-[0_1px_2px_rgb(15_42_40/0.04)]',
        tone === 'danger' ? 'border-bad/30' : 'border-line',
        className,
      )}
    >
      {hasHeader && (
        <header
          className={cn(
            'flex flex-wrap items-start justify-between gap-3 px-5 pt-4',
            padded ? 'pb-0' : 'border-b border-line pb-4',
          )}
        >
          <div className="min-w-0">
            {title && (
              <h2 className={cn('text-[15px] font-semibold', tone === 'danger' ? 'text-bad' : 'text-ink')}>{title}</h2>
            )}
            {description && <p className="mt-0.5 text-sm text-soft">{description}</p>}
          </div>
          {actions && <div className="flex shrink-0 items-center gap-2">{actions}</div>}
        </header>
      )}
      {children !== undefined && <div className={cn(padded && 'p-5', padded && hasHeader && 'pt-4')}>{children}</div>}
    </section>
  );
}
