'use client';

import type { KeyboardEvent, ReactNode } from 'react';
import { cn } from './cn';
import { Skeleton } from './skeleton';

export interface Column<T> {
  key: string;
  header: ReactNode;
  cell: (row: T) => ReactNode;
  className?: string;
}

export interface DataTableProps<T> {
  columns: Column<T>[];
  rows: T[];
  loading: boolean;
  onRowClick?: (row: T) => void;
  /** Shown instead of rows when not loading and rows is empty (usually an EmptyState). */
  empty: ReactNode;
  /** Phones (<768px) get a card list instead of the table. */
  mobileCard: (row: T) => ReactNode;
  rowKey?: (row: T, index: number) => string;
  skeletonRows?: number;
}

const defaultKey = (row: unknown, i: number) => {
  const id = (row as { id?: unknown } | null)?.id;
  return typeof id === 'string' || typeof id === 'number' ? String(id) : String(i);
};

export function DataTable<T>({
  columns,
  rows,
  loading,
  onRowClick,
  empty,
  mobileCard,
  rowKey = defaultKey,
  skeletonRows = 6,
}: DataTableProps<T>) {
  if (!loading && rows.length === 0) return <>{empty}</>;

  const onKey = (row: T) => (e: KeyboardEvent) => {
    if (onRowClick && (e.key === 'Enter' || e.key === ' ')) {
      e.preventDefault();
      onRowClick(row);
    }
  };
  const skeletons = Array.from({ length: skeletonRows }, (_, i) => i);

  return (
    <div aria-busy={loading || undefined}>
      {/* Tablet and desktop */}
      <div className="hidden overflow-x-auto md:block">
        <table className="w-full border-collapse text-left text-sm">
          <thead>
            <tr className="border-b border-line bg-bg/70">
              {columns.map((c) => (
                <th
                  key={c.key}
                  scope="col"
                  className={cn('h-10 px-4 text-[13px] font-medium whitespace-nowrap text-soft first:pl-5 last:pr-5', c.className)}
                >
                  {c.header}
                </th>
              ))}
            </tr>
          </thead>
          <tbody>
            {loading
              ? skeletons.map((i) => (
                  <tr key={i} data-testid="skeleton-row" className="h-12 border-b border-line last:border-0">
                    {columns.map((c, ci) => (
                      <td key={c.key} className="px-4 first:pl-5 last:pr-5">
                        <Skeleton className={cn('h-3.5', ci === 0 ? 'w-36' : 'w-16')} />
                      </td>
                    ))}
                  </tr>
                ))
              : rows.map((row, i) => (
                  <tr
                    key={rowKey(row, i)}
                    onClick={onRowClick && (() => onRowClick(row))}
                    onKeyDown={onRowClick && onKey(row)}
                    tabIndex={onRowClick ? 0 : undefined}
                    className={cn(
                      'h-12 border-b border-line text-ink tabular-nums transition-colors last:border-0',
                      onRowClick &&
                        'cursor-pointer outline-none hover:bg-band/50 focus-visible:bg-band/60 focus-visible:shadow-[inset_2px_0_0_var(--color-teal)]',
                    )}
                  >
                    {columns.map((c) => (
                      <td key={c.key} className={cn('px-4 py-2 first:pl-5 last:pr-5', c.className)}>
                        {c.cell(row)}
                      </td>
                    ))}
                  </tr>
                ))}
          </tbody>
        </table>
      </div>

      {/* Phone */}
      <ul className="divide-y divide-line md:hidden">
        {loading
          ? skeletons.map((i) => (
              <li key={i} data-testid="skeleton-row" className="flex flex-col gap-2 px-4 py-4">
                <Skeleton className="h-4 w-40" />
                <Skeleton className="h-3 w-24" />
              </li>
            ))
          : rows.map((row, i) => (
              <li key={rowKey(row, i)}>
                {onRowClick ? (
                  <button
                    type="button"
                    onClick={() => onRowClick(row)}
                    className="block min-h-11 w-full px-4 py-3.5 text-left transition-colors hover:bg-band/50 focus-visible:bg-band/60 focus-visible:outline-none"
                  >
                    {mobileCard(row)}
                  </button>
                ) : (
                  <div className="px-4 py-3.5">{mobileCard(row)}</div>
                )}
              </li>
            ))}
      </ul>
    </div>
  );
}
