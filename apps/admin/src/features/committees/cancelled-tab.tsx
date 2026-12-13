'use client';

import { Ban } from 'lucide-react';
import { DataTable, EmptyState, type Column } from '@/components/ui';
import { bnDigits, fmtDateTime } from '@/lib/format';
import type { CancelledRow } from './api';

export function CancelledTab({ rows }: { rows: CancelledRow[] }) {
  const columns: Column<CancelledRow>[] = [
    { key: 'n', header: 'রাউন্ড', cell: (r) => bnDigits(r.round_number) },
    { key: 'w', header: 'বিজয়ী', cell: (r) => r.winner_label ?? '—' },
    { key: 'd', header: 'ড্র', cell: (r) => fmtDateTime(r.drawn_at) },
    { key: 'c', header: 'বাতিল', cell: (r) => (r.cancelled_at ? fmtDateTime(r.cancelled_at) : '—') },
    { key: 'r', header: 'কারণ', cell: (r) => r.reason || '—' },
  ];
  return (
    <DataTable
      columns={columns}
      rows={rows}
      loading={false}
      empty={<EmptyState icon={Ban} title="কোনো বাতিল ড্র নেই" />}
      mobileCard={(r) => (
        <div className="space-y-1 p-4 text-sm">
          <p className="font-medium text-ink">
            রাউন্ড {bnDigits(r.round_number)} · {r.winner_label ?? '—'}
          </p>
          <p className="text-soft">{r.reason || 'কারণ লেখা নেই'}</p>
        </div>
      )}
    />
  );
}
