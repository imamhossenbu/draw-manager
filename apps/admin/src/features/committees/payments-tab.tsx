'use client';

import { useState } from 'react';
import { useQuery } from '@tanstack/react-query';
import { Wallet } from 'lucide-react';
import { Button, DataTable, EmptyState, Select, StatusBadge, type Column } from '@/components/ui';
import { friendlyError } from '@/lib/errors';
import { bnDigits, fmtDate, money } from '@/lib/format';
import { getPayments, type PaymentRow, type RoundRow } from './api';

/** The latest drawn round, else the first upcoming one, else the first. */
export function defaultRound(rounds: RoundRow[]): string {
  const drawn = rounds.filter((r) => r.status === 'drawn');
  if (drawn.length) return drawn.reduce((a, b) => (b.number > a.number ? b : a)).id;
  const up = rounds.filter((r) => r.status !== 'drawn');
  if (up.length) return up.reduce((a, b) => (b.number < a.number ? b : a)).id;
  return '';
}

function Paid({ r, daily }: { r: PaymentRow; daily: boolean }) {
  if (daily) {
    if (r.days_paid == null || r.days_total == null) return <StatusBadge tone="gray">—</StatusBadge>;
    const full = (r.days_total ?? 0) > 0 && (r.days_paid ?? 0) >= (r.days_total ?? 0);
    return (
      <StatusBadge tone={full ? 'green' : (r.days_paid ?? 0) > 0 ? 'amber' : 'gray'}>
        {`${bnDigits(r.days_paid)}/${bnDigits(r.days_total)} দিন`}
      </StatusBadge>
    );
  }
  return <StatusBadge tone={r.paid ? 'green' : 'gray'}>{r.paid ? 'দিয়েছে' : 'দেয়নি'}</StatusBadge>;
}

const detail = (r: PaymentRow) =>
  r.paid && r.amount != null ? [money(r.amount), r.paid_on ? fmtDate(r.paid_on) : null, r.method].filter(Boolean).join(' · ') : '—';

export function PaymentsTab({ id, rounds }: { id: string; rounds: RoundRow[] }) {
  const [round, setRound] = useState(() => defaultRound(rounds));
  const q = useQuery({ queryKey: ['committees', 'payments', id, round], queryFn: () => getPayments(id, round), enabled: Boolean(round) });

  if (rounds.length === 0) return <EmptyState icon={Wallet} title="কোনো রাউন্ড নেই" />;
  const daily = q.data?.mode === 'daily';
  const options = rounds.map((r) => ({
    value: r.id,
    label: `রাউন্ড ${bnDigits(r.number)} · ${fmtDate(r.scheduled_date)}${r.status === 'drawn' ? ' · ড্র হয়েছে' : ''}`,
  }));
  const columns: Column<PaymentRow>[] = [
    { key: 'label', header: 'শেয়ার', cell: (r) => r.label },
    { key: 'member', header: 'সদস্য', cell: (r) => r.member_name },
    { key: 'paid', header: 'কিস্তি', cell: (r) => <Paid r={r} daily={daily} /> },
    ...(daily ? [] : [{ key: 'detail', header: 'বিবরণ', cell: (r: PaymentRow) => detail(r) }]),
  ];

  return (
    <div>
      <div className="flex flex-wrap items-end justify-between gap-3 p-5">
        <Select label="রাউন্ড" value={round} onChange={setRound} options={options} className="w-full sm:w-80" />
        {daily && q.data && (
          <p className="text-sm text-soft">
            সময়কাল: {q.data.period_from && q.data.period_to ? `${fmtDate(q.data.period_from)} – ${fmtDate(q.data.period_to)}` : '—'}
          </p>
        )}
      </div>
      {q.isError ? (
        <div className="flex flex-col items-center gap-3 px-6 py-10 text-center">
          <p className="text-sm text-bad">{friendlyError(q.error)}</p>
          <Button variant="secondary" onClick={() => q.refetch()}>
            আবার চেষ্টা করুন
          </Button>
        </div>
      ) : (
        <DataTable
          columns={columns}
          rows={q.data?.rows ?? []}
          loading={q.isLoading}
          rowKey={(r) => r.share_id}
          empty={<EmptyState icon={Wallet} title="কোনো শেয়ার নেই" />}
          mobileCard={(r) => (
            <div className="flex items-center justify-between gap-2 p-4 text-sm">
              <div className="min-w-0">
                <p className="font-medium text-ink">{r.label}</p>
                <p className="text-soft">{r.member_name}{!daily && r.paid ? ` · ${detail(r)}` : ''}</p>
              </div>
              <Paid r={r} daily={daily} />
            </div>
          )}
        />
      )}
    </div>
  );
}
