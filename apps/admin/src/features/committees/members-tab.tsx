'use client';

import { Users } from 'lucide-react';
import { DataTable, EmptyState, StatusBadge, type Column } from '@/components/ui';
import { bnDigits } from '@/lib/format';
import type { MemberRow } from './api';

const MEMBER_STATUS: Record<string, string> = { pending: 'অপেক্ষায়', approved: 'অনুমোদিত', rejected: 'বাতিল', removed: 'সরানো' };

function Name({ m }: { m: MemberRow }) {
  return (
    <span className="inline-flex flex-wrap items-center gap-1.5">
      {m.display_name}
      {!m.has_app && <StatusBadge tone="gray">অ্যাপ নেই</StatusBadge>}
    </span>
  );
}

export function MembersTab({ members }: { members: MemberRow[] }) {
  const columns: Column<MemberRow>[] = [
    { key: 'name', header: 'নাম', cell: (m) => <Name m={m} /> },
    { key: 'phone', header: 'ফোন', cell: (m) => (m.phone ? bnDigits(m.phone) : '—') },
    { key: 'role', header: 'ভূমিকা', cell: (m) => (m.role === 'manager' ? 'ম্যানেজার' : 'সদস্য') },
    { key: 'status', header: 'অবস্থা', cell: (m) => MEMBER_STATUS[m.status] ?? m.status },
    { key: 'shares', header: 'শেয়ার', cell: (m) => (m.shares.length ? m.shares.map((s) => s.label).join(', ') : '—') },
  ];
  return (
    <DataTable
      columns={columns}
      rows={members}
      loading={false}
      empty={<EmptyState icon={Users} title="কোনো সদস্য নেই" />}
      mobileCard={(m) => (
        <div className="space-y-1 p-4 text-sm">
          <p className="font-medium text-ink">
            <Name m={m} />
          </p>
          <p className="text-soft">
            {m.phone ? bnDigits(m.phone) : '—'} · {m.role === 'manager' ? 'ম্যানেজার' : 'সদস্য'} ·{' '}
            {MEMBER_STATUS[m.status] ?? m.status}
          </p>
          {m.shares.length > 0 && <p className="text-soft">শেয়ার: {m.shares.map((s) => s.label).join(', ')}</p>}
        </div>
      )}
    />
  );
}
