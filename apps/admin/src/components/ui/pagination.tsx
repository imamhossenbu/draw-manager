'use client';

import { ChevronLeft, ChevronRight } from 'lucide-react';
import { bnDigits } from '@/lib/format';

export interface PaginationProps {
  /** 1-based. */
  page: number;
  pageSize: number;
  total: number;
  onPage: (page: number) => void;
}

const navBtn =
  'grid size-9 place-items-center rounded-lg border border-line bg-white text-muted transition-colors hover:bg-bg hover:text-ink disabled:pointer-events-none disabled:opacity-40 pointer-coarse:size-11';

export function Pagination({ page, pageSize, total, onPage }: PaginationProps) {
  if (total <= 0) return null;
  const pages = Math.max(1, Math.ceil(total / pageSize));
  const start = (page - 1) * pageSize + 1;
  const end = Math.min(total, page * pageSize);
  return (
    <nav aria-label="পাতা" className="flex items-center justify-between gap-3 px-5 py-3 text-sm text-soft tabular-nums">
      <p>
        {bnDigits(start)}–{bnDigits(end)}, মোট {bnDigits(total)}
      </p>
      <div className="flex items-center gap-2">
        <span className="mr-1 hidden sm:inline">
          {bnDigits(pages)} পাতার {bnDigits(page)}
        </span>
        <button type="button" className={navBtn} aria-label="আগের পাতা" disabled={page <= 1} onClick={() => onPage(page - 1)}>
          <ChevronLeft className="size-4" aria-hidden />
        </button>
        <button type="button" className={navBtn} aria-label="পরের পাতা" disabled={page >= pages} onClick={() => onPage(page + 1)}>
          <ChevronRight className="size-4" aria-hidden />
        </button>
      </div>
    </nav>
  );
}
