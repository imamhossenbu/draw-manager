'use client';

import { Trophy } from 'lucide-react';
import { DataTable, EmptyState, StatusBadge, type Column } from '@/components/ui';
import { bnDigits, fmtDate, money } from '@/lib/format';
import type { RoundRow } from './api';

function Status({ r }: { r: RoundRow }) {
  return <StatusBadge tone={r.status === 'drawn' ? 'green' : 'gray'}>{r.status === 'drawn' ? 'ড্র হয়েছে' : 'আসছে'}</StatusBadge>;
}

export function RoundsTab({ rounds }: { rounds: RoundRow[] }) {
  const columns: Column<RoundRow>[] = [
    { key: 'n', header: 'রাউন্ড', cell: (r) => bnDigits(r.number) },
    { key: 'date', header: 'তারিখ', cell: (r) => fmtDate(r.scheduled_date) },
    { key: 'status', header: 'অবস্থা', cell: (r) => <Status r={r} /> },
    { key: 'winner', header: 'বিজয়ী', cell: (r) => r.winner_label ?? '—' },
    { key: 'pot', header: 'পট', cell: (r) => (r.pot == null ? '—' : money(r.pot)) },
    {
      key: 'payout',
      header: 'টাকা দেওয়া',
      cell: (r) => (r.payout_given_at ? fmtDate(r.payout_given_at) : '—'),
    },
  ];
  return (
    <DataTable
      columns={columns}
      rows={rounds}
      loading={false}
      empty={<EmptyState icon={Trophy} title="কোনো রাউন্ড নেই" />}
      mobileCard={(r) => (
        <div className="space-y-1 p-4 text-sm">
          <div className="flex items-center justify-between gap-2">
            <p className="font-medium text-ink">রাউন্ড {bnDigits(r.number)}</p>
            <Status r={r} />
          </div>
          <p className="text-soft">
            {fmtDate(r.scheduled_date)} · বিজয়ী {r.winner_label ?? '—'} · {r.pot == null ? '—' : money(r.pot)}
          </p>
        </div>
      )}
    />
  );
}
