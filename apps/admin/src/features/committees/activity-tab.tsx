'use client';

import { useQuery } from '@tanstack/react-query';
import { History } from 'lucide-react';
import { Button, EmptyState, Skeleton } from '@/components/ui';
import { friendlyError } from '@/lib/errors';
import { fmtDateTime } from '@/lib/format';
import { getActivity } from './api';

const ACTION: Record<string, string> = { INSERT: 'যোগ', UPDATE: 'বদল', DELETE: 'মোছা', insert: 'যোগ', update: 'বদল', delete: 'মোছা' };

export function ActivityTab({ id }: { id: string }) {
  const q = useQuery({ queryKey: ['committees', 'activity', id], queryFn: () => getActivity(id) });
  if (q.isLoading) {
    return (
      <div className="space-y-3 p-5">
        {[0, 1, 2].map((i) => (
          <Skeleton key={i} className="h-10 w-full" />
        ))}
      </div>
    );
  }
  if (q.isError) {
    return (
      <div className="flex flex-col items-center gap-3 px-6 py-10 text-center">
        <p className="text-sm text-bad">{friendlyError(q.error)}</p>
        <Button variant="secondary" onClick={() => q.refetch()}>
          আবার চেষ্টা করুন
        </Button>
      </div>
    );
  }
  const rows = q.data ?? [];
  if (rows.length === 0) return <EmptyState icon={History} title="এখনো কোনো কাজের লগ নেই" />;
  return (
    <ul className="divide-y divide-line">
      {rows.map((r) => (
        <li key={r.id} className="flex flex-wrap items-center justify-between gap-x-4 gap-y-1 px-5 py-3 text-sm">
          <p className="min-w-0 text-ink">
            <span className="font-medium">{ACTION[r.action] ?? r.action}</span> · {r.table_name}
            <span className="text-soft"> · {r.actor_name ?? 'সিস্টেম'}</span>
          </p>
          <time className="text-[13px] text-soft" dateTime={r.created_at}>
            {fmtDateTime(r.created_at)}
          </time>
        </li>
      ))}
    </ul>
  );
}
