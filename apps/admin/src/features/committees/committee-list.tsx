'use client';

import Link from 'next/link';
import { usePathname, useRouter, useSearchParams } from 'next/navigation';
import { useQuery } from '@tanstack/react-query';
import { Landmark } from 'lucide-react';
import { Button, DataTable, EmptyState, Pagination, SearchField, Select, StatusBadge, type Column } from '@/components/ui';
import { PageHeader } from '@/components/layout/page-header';
import { RequirePerm } from '@/features/auth/can';
import { friendlyError } from '@/lib/errors';
import { bnDigits, fmtDate } from '@/lib/format';
import { listCommittees, MODE_LABEL, PAGE_SIZE, STATUS_LABEL, type CommitteeFilters, type CommitteeRow } from './api';

export function StatusBadges({ status, blocked }: { status: string; blocked: boolean }) {
  const tone = status === 'running' ? 'green' : status === 'setup' ? 'amber' : 'gray';
  return (
    <span className="inline-flex flex-wrap items-center gap-1.5">
      <StatusBadge tone={tone}>{STATUS_LABEL[status] ?? status}</StatusBadge>
      {blocked && <StatusBadge tone="red">বন্ধ</StatusBadge>}
    </span>
  );
}

const STATUS_OPTS = [
  { value: '', label: 'সব অবস্থা' },
  { value: 'setup', label: 'প্রস্তুতি' },
  { value: 'running', label: 'চলমান' },
  { value: 'finished', label: 'শেষ' },
];
const MODE_OPTS = [
  { value: '', label: 'সব ধরন' },
  { value: 'per_draw', label: 'প্রতি ড্র' },
  { value: 'daily', label: 'দৈনিক' },
];
const BLOCK_OPTS = [
  { value: '', label: 'ব্লক: সব' },
  { value: 'true', label: 'ব্লক করা' },
  { value: 'false', label: 'ব্লক নয়' },
];

const href = (id: string) => `/committees/view?id=${encodeURIComponent(id)}`;

function List() {
  const router = useRouter();
  const pathname = usePathname();
  const sp = useSearchParams();
  const f: CommitteeFilters = {
    q: sp.get('q') ?? '',
    status: sp.get('status') ?? '',
    mode: sp.get('mode') ?? '',
    blocked: sp.get('blocked') ?? '',
    page: Math.max(1, Number(sp.get('page')) || 1),
  };
  const set = (patch: Partial<CommitteeFilters>) => {
    const next = { ...f, page: 1, ...patch };
    const p = new URLSearchParams();
    if (next.q) p.set('q', next.q);
    if (next.status) p.set('status', next.status);
    if (next.mode) p.set('mode', next.mode);
    if (next.blocked) p.set('blocked', next.blocked);
    if (next.page > 1) p.set('page', String(next.page));
    const qs = p.toString();
    router.replace(qs ? `${pathname}?${qs}` : pathname);
  };

  const q = useQuery({ queryKey: ['committees', 'list', f], queryFn: () => listCommittees(f), placeholderData: (p) => p });
  const filtered = Boolean(f.q || f.status || f.mode || f.blocked);

  const columns: Column<CommitteeRow>[] = [
    {
      key: 'name',
      header: 'কমিটি',
      cell: (r) => (
        <Link href={href(r.id)} className="font-medium text-teal-dark hover:underline">
          {r.name}
        </Link>
      ),
    },
    { key: 'code', header: 'কোড', cell: (r) => <span className="tabular-nums">{r.join_code}</span> },
    {
      key: 'manager',
      header: 'ম্যানেজার',
      cell: (r) => (
        <span>
          {r.manager_name ?? '—'}
          {r.manager_phone && <span className="block text-[13px] text-soft">{bnDigits(r.manager_phone)}</span>}
        </span>
      ),
    },
    { key: 'members', header: 'সদস্য', cell: (r) => bnDigits(r.members) },
    { key: 'shares', header: 'শেয়ার', cell: (r) => bnDigits(r.shares) },
    { key: 'mode', header: 'কিস্তি', cell: (r) => MODE_LABEL[r.kisti_mode] ?? r.kisti_mode },
    { key: 'rounds', header: 'ড্র', cell: (r) => `${bnDigits(r.rounds_drawn)}/${bnDigits(r.rounds_total)}` },
    { key: 'status', header: 'অবস্থা', cell: (r) => <StatusBadges status={r.status} blocked={r.is_blocked} /> },
    { key: 'created', header: 'তৈরি', cell: (r) => fmtDate(r.created_at) },
  ];

  return (
    <>
      <PageHeader title="কমিটি" />
      <div className="mb-4 grid gap-3 sm:grid-cols-2 lg:grid-cols-[1fr_180px_180px_180px]">
        <SearchField value={f.q} onChange={(q) => set({ q })} placeholder="কমিটির নাম, কোড বা ম্যানেজারের ফোন" />
        <Select label="অবস্থা" hideLabel value={f.status} onChange={(status) => set({ status })} options={STATUS_OPTS} />
        <Select label="কিস্তির ধরন" hideLabel value={f.mode} onChange={(mode) => set({ mode })} options={MODE_OPTS} />
        <Select label="ব্লক" hideLabel value={f.blocked} onChange={(blocked) => set({ blocked })} options={BLOCK_OPTS} />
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
                  icon={Landmark}
                  title={filtered ? 'কিছু পাওয়া যায়নি' : 'এখনো কোনো কমিটি নেই'}
                  body={filtered ? 'খোঁজা বা ফিল্টার বদলে দেখুন।' : undefined}
                />
              }
              mobileCard={(r) => (
                <div className="space-y-1.5 p-4">
                  <div className="flex items-start justify-between gap-2">
                    <Link href={href(r.id)} className="font-medium text-teal-dark">
                      {r.name}
                    </Link>
                    <StatusBadges status={r.status} blocked={r.is_blocked} />
                  </div>
                  <p className="text-[13px] text-soft">
                    {r.manager_name ?? '—'} · সদস্য {bnDigits(r.members)} · শেয়ার {bnDigits(r.shares)} · {MODE_LABEL[r.kisti_mode] ?? r.kisti_mode} · ড্র{' '}
                    {bnDigits(r.rounds_drawn)}/{bnDigits(r.rounds_total)}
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

export function CommitteeList() {
  return (
    <RequirePerm perm="committees.view">
      <List />
    </RequirePerm>
  );
}
