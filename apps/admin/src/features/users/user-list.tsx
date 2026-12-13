'use client';

import Link from 'next/link';
import { usePathname, useRouter, useSearchParams } from 'next/navigation';
import { useQuery } from '@tanstack/react-query';
import { Users } from 'lucide-react';
import { Button, DataTable, EmptyState, Pagination, SearchField, Select, StatusBadge, type Column } from '@/components/ui';
import { PageHeader } from '@/components/layout/page-header';
import { RequirePerm } from '@/features/auth/can';
import { friendlyError } from '@/lib/errors';
import { bnDigits, fmtDate } from '@/lib/format';
import { listUsers, PAGE_SIZE, type UserFilters, type UserRow } from './api';
import { Avatar } from './avatar';
import { localPhone } from './phone-display';

export function UserBadges({ blocked, admin, deleting }: { blocked: boolean; admin: boolean; deleting: boolean }) {
  if (!blocked && !admin && !deleting) return <span className="text-soft">—</span>;
  return (
    <span className="inline-flex flex-wrap items-center gap-1.5">
      {blocked && <StatusBadge tone="red">ব্লক</StatusBadge>}
      {admin && <StatusBadge tone="green">অ্যাডমিন</StatusBadge>}
      {deleting && <StatusBadge tone="amber">মোছার অনুরোধ</StatusBadge>}
    </span>
  );
}

const TRI = [
  { value: '', label: 'সব' },
  { value: 'true', label: 'হ্যাঁ' },
  { value: 'false', label: 'না' },
];

const href = (id: string) => `/users/view?id=${encodeURIComponent(id)}`;

function List() {
  const router = useRouter();
  const pathname = usePathname();
  const sp = useSearchParams();
  const f: UserFilters = {
    q: sp.get('q') ?? '',
    blocked: sp.get('blocked') ?? '',
    managers: sp.get('managers') ?? '',
    deleting: sp.get('deleting') ?? '',
    page: Math.max(1, Number(sp.get('page')) || 1),
  };
  const set = (patch: Partial<UserFilters>) => {
    const next = { ...f, page: 1, ...patch };
    const p = new URLSearchParams();
    if (next.q) p.set('q', next.q);
    if (next.blocked) p.set('blocked', next.blocked);
    if (next.managers) p.set('managers', next.managers);
    if (next.deleting) p.set('deleting', next.deleting);
    if (next.page > 1) p.set('page', String(next.page));
    const qs = p.toString();
    router.replace(qs ? `${pathname}?${qs}` : pathname);
  };

  const q = useQuery({ queryKey: ['users', 'list', f], queryFn: () => listUsers(f), placeholderData: (p) => p });
  const filtered = Boolean(f.q || f.blocked || f.managers || f.deleting);

  const columns: Column<UserRow>[] = [
    {
      key: 'name',
      header: 'নাম',
      cell: (r) => (
        <span className="flex items-center gap-3">
          <Avatar name={r.full_name} url={r.avatar_url} />
          <Link href={href(r.id)} className="font-medium text-teal-dark hover:underline">
            {r.full_name}
          </Link>
        </span>
      ),
    },
    { key: 'phone', header: 'ফোন', cell: (r) => (r.phone ? <span className="tabular-nums">{localPhone(r.phone)}</span> : '—') },
    {
      key: 'email',
      header: 'ইমেইল',
      cell: (r) =>
        r.email ? (
          <span>
            {r.email}
            {!r.email_verified && <span className="block text-[13px] text-soft">যাচাই হয়নি</span>}
          </span>
        ) : (
          '—'
        ),
    },
    { key: 'committees', header: 'কমিটি', cell: (r) => bnDigits(r.committees) },
    { key: 'managing', header: 'ম্যানেজার', cell: (r) => bnDigits(r.managing) },
    { key: 'status', header: 'অবস্থা', cell: (r) => <UserBadges blocked={r.is_blocked} admin={r.is_admin} deleting={r.deletion_requested} /> },
    { key: 'created', header: 'যোগ দিয়েছেন', cell: (r) => fmtDate(r.created_at) },
  ];

  return (
    <>
      <PageHeader title="ইউজার" />
      <div className="mb-4 grid gap-3 sm:grid-cols-2 lg:grid-cols-[1fr_160px_160px_160px]">
        <SearchField value={f.q} onChange={(q) => set({ q })} placeholder="নাম, ফোন বা ইমেইল" />
        <Select label="ব্লক করা" value={f.blocked} onChange={(blocked) => set({ blocked })} options={TRI} />
        <Select label="ম্যানেজার" value={f.managers} onChange={(managers) => set({ managers })} options={TRI} />
        <Select label="মোছার অনুরোধ" value={f.deleting} onChange={(deleting) => set({ deleting })} options={TRI} />
      </div>
      <div className="overflow-hidden rounded-xl border border-line bg-white">
        {q.isError ? (
          <div className="flex flex-col items-center gap-3 px-6 py-10 text-center">
            <p className="text-sm text-bad">{friendlyError(q.error)}</p>
            <Button variant="secondary" onClick={() => q.refetch()}>
              আবার চেষ্টা করুন
            </Button>
          </div>
        ) : (
          <>
            <DataTable
              columns={columns}
              rows={q.data?.rows ?? []}
              loading={q.isLoading}
              onRowClick={(r) => router.push(href(r.id))}
              empty={
                <EmptyState
                  icon={Users}
                  title={filtered ? 'কিছু পাওয়া যায়নি' : 'এখনো কোনো ইউজার নেই'}
                  body={filtered ? 'খোঁজা বা ফিল্টার বদলে দেখুন।' : undefined}
                />
              }
              mobileCard={(r) => (
                <div className="space-y-1.5 p-4">
                  <div className="flex items-start justify-between gap-2">
                    <span className="flex items-center gap-3">
                      <Avatar name={r.full_name} url={r.avatar_url} />
                      <Link href={href(r.id)} className="font-medium text-teal-dark">
                        {r.full_name}
                      </Link>
                    </span>
                    <UserBadges blocked={r.is_blocked} admin={r.is_admin} deleting={r.deletion_requested} />
                  </div>
                  <p className="text-[13px] text-soft">
                    {r.phone ? `${localPhone(r.phone)} · ` : ''}কমিটি {bnDigits(r.committees)} · ম্যানেজার {bnDigits(r.managing)}
                  </p>
                </div>
              )}
            />
            <Pagination page={f.page} pageSize={PAGE_SIZE} total={q.data?.total ?? 0} onPage={(page) => set({ page })} />
          </>
        )}
      </div>
    </>
  );
}

export function UserList() {
  return (
    <RequirePerm perm="users.view">
      <List />
    </RequirePerm>
  );
}
