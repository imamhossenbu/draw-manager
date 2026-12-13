'use client';

import { useQuery } from '@tanstack/react-query';
import { Megaphone } from 'lucide-react';
import { useState } from 'react';
import { Button, DataTable, EmptyState, Pagination, type Column } from '@/components/ui';
import { friendlyError } from '@/lib/errors';
import { bnDigits, fmtDateTime } from '@/lib/format';
import { listBroadcasts, PAGE_SIZE, TARGET_LABEL, type BroadcastRow } from './api';

export const HISTORY_KEY = ['broadcast', 'history'];

function targetText(r: BroadcastRow) {
  const t = TARGET_LABEL[r.target] ?? r.target;
  return r.target === 'committees' ? `${t} (${bnDigits(r.committee_count)}টি)` : t;
}

export function BroadcastHistory() {
  const [page, setPage] = useState(1);
  const q = useQuery({ queryKey: [...HISTORY_KEY, page], queryFn: () => listBroadcasts(page), placeholderData: (p) => p });

  const columns: Column<BroadcastRow>[] = [
    { key: 'title', header: 'শিরোনাম', cell: (r) => <span className="font-medium text-ink">{r.title}</span> },
    { key: 'target', header: 'লক্ষ্য', cell: targetText },
    { key: 'sent', header: 'পেয়েছেন', cell: (r) => `${bnDigits(r.sent_count)} জন` },
    { key: 'by', header: 'পাঠিয়েছেন', cell: (r) => r.created_by_name ?? '—' },
    { key: 'at', header: 'সময়', cell: (r) => fmtDateTime(r.sent_at) },
  ];

  if (q.isError)
    return (
      <div className="flex flex-col items-center gap-3 px-6 py-10 text-center">
        <p className="text-sm text-bad">{friendlyError(q.error)}</p>
        <Button variant="secondary" onClick={() => q.refetch()}>
          আবার চেষ্টা করুন
        </Button>
      </div>
    );

  return (
    <>
      <DataTable
        columns={columns}
        rows={q.data?.rows ?? []}
        loading={q.isLoading}
        empty={<EmptyState icon={Megaphone} title="এখনো কিছু পাঠানো হয়নি" body="পাঠানো Notification এখানে জমা থাকবে।" />}
        mobileCard={(r) => (
          <div className="space-y-1 p-4">
            <p className="font-medium text-ink">{r.title}</p>
            <p className="text-[13px] text-soft">
              {targetText(r)} · {bnDigits(r.sent_count)} জন · {fmtDateTime(r.sent_at)}
            </p>
            <p className="text-[13px] text-soft">{r.created_by_name ?? '—'}</p>
          </div>
        )}
      />
      <Pagination page={page} pageSize={PAGE_SIZE} total={q.data?.total ?? 0} onPage={setPage} />
    </>
  );
}
