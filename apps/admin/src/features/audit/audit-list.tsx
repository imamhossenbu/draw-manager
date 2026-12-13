'use client';

import Link from 'next/link';
import { usePathname, useRouter, useSearchParams } from 'next/navigation';
import { useState } from 'react';
import { useQuery } from '@tanstack/react-query';
import { ScrollText } from 'lucide-react';
import { Button, DataTable, Drawer, EmptyState, Pagination, Select, type Column } from '@/components/ui';
import { PageHeader } from '@/components/layout/page-header';
import { RequirePerm } from '@/features/auth/can';
import { friendlyError } from '@/lib/errors';
import { fmtDateTime } from '@/lib/format';
import { listAudit, listAuditAdmins, PAGE_SIZE, type AuditFilters, type AuditRow } from './api';
import { ACTION_LABELS, actionLabel } from './action-labels';
import { DatePicker } from './date-picker';

function targetHref(r: AuditRow): string | null {
  if (!r.target_id) return null;
  if (r.target_type === 'committee') return `/committees/view?id=${encodeURIComponent(r.target_id)}`;
  if (r.target_type === 'user') return `/users/view?id=${encodeURIComponent(r.target_id)}`;
  return null;
}

function Target({ r }: { r: AuditRow }) {
  const label = r.target_label ?? r.target_id;
  if (!label) return <span className="text-soft">—</span>;
  const href = targetHref(r);
  return href ? (
    <Link href={href} className="font-medium text-teal-dark hover:underline">
      {label}
    </Link>
  ) : (
    <span>{label}</span>
  );
}

const show = (v: unknown): string => (v !== null && typeof v === 'object' ? JSON.stringify(v) : String(v ?? '—'));

function Detail({ r }: { r: AuditRow }) {
  const entries = Object.entries(r.detail ?? {});
  const isConfig = r.action === 'app_config.update';
  return (
    <div className="space-y-4 p-5 text-sm">
      <dl className="space-y-1">
        <div className="flex justify-between gap-3">
          <dt className="text-soft">কাজ</dt>
          <dd className="font-medium text-ink">{actionLabel(r.action)}</dd>
        </div>
        <div className="flex justify-between gap-3">
          <dt className="text-soft">কে করেছেন</dt>
          <dd>{r.admin_name ?? 'অজানা'}</dd>
        </div>
        <div className="flex justify-between gap-3">
          <dt className="text-soft">কখন</dt>
          <dd>{fmtDateTime(r.created_at)}</dd>
        </div>
        <div className="flex justify-between gap-3">
          <dt className="text-soft">বিষয়</dt>
          <dd>
            <Target r={r} />
          </dd>
        </div>
      </dl>
      {entries.length === 0 ? (
        <p className="text-soft">বাড়তি কোনো তথ্য নেই।</p>
      ) : isConfig ? (
        <table className="w-full border-collapse text-left">
          <thead>
            <tr className="border-b border-line text-[13px] text-soft">
              <th className="py-2 pr-2 font-medium">সেটিং</th>
              <th className="py-2 pr-2 font-medium">আগে</th>
              <th className="py-2 font-medium">এখন</th>
            </tr>
          </thead>
          <tbody>
            {entries.map(([k, v]) => {
              const ft = (v ?? {}) as { from?: unknown; to?: unknown };
              return (
                <tr key={k} className="border-b border-line/60 align-top">
                  <td className="py-2 pr-2 font-medium break-all text-ink">{k}</td>
                  <td className="py-2 pr-2 break-all text-muted">{show(ft.from)}</td>
                  <td className="py-2 break-all text-ink">{show(ft.to)}</td>
                </tr>
              );
            })}
          </tbody>
        </table>
      ) : (
        <dl className="space-y-2">
          {entries.map(([k, v]) => (
            <div key={k} className="flex justify-between gap-3 border-b border-line/60 pb-2">
              <dt className="break-all text-soft">{k}</dt>
              <dd className="text-right break-all text-ink">{show(v)}</dd>
            </div>
          ))}
        </dl>
      )}
    </div>
  );
}

const ALL = { value: '', label: 'সব' };
const ACTION_OPTIONS = [ALL, ...Object.entries(ACTION_LABELS).map(([value, label]) => ({ value, label }))];

function List() {
  const router = useRouter();
  const pathname = usePathname();
  const sp = useSearchParams();
  const [open, setOpen] = useState<AuditRow | null>(null);
  const f: AuditFilters = {
    admin: sp.get('admin') ?? '',
    action: sp.get('action') ?? '',
    from: sp.get('from') ?? '',
    to: sp.get('to') ?? '',
    page: Math.max(1, Number(sp.get('page')) || 1),
  };
  const set = (patch: Partial<AuditFilters>) => {
    const next = { ...f, page: 1, ...patch };
    const p = new URLSearchParams();
    if (next.admin) p.set('admin', next.admin);
    if (next.action) p.set('action', next.action);
    if (next.from) p.set('from', next.from);
    if (next.to) p.set('to', next.to);
    if (next.page > 1) p.set('page', String(next.page));
    const qs = p.toString();
    router.replace(qs ? `${pathname}?${qs}` : pathname);
  };

  const q = useQuery({ queryKey: ['audit', 'list', f], queryFn: () => listAudit(f), placeholderData: (p) => p });
  const admins = useQuery({ queryKey: ['audit', 'admins'], queryFn: listAuditAdmins });
  const filtered = Boolean(f.admin || f.action || f.from || f.to);
  const adminOptions = [ALL, ...(admins.data ?? []).map((a) => ({ value: a.id, label: a.name }))];

  const columns: Column<AuditRow>[] = [
    { key: 'when', header: 'কখন', cell: (r) => <span className="whitespace-nowrap">{fmtDateTime(r.created_at)}</span> },
    { key: 'admin', header: 'অ্যাডমিন', cell: (r) => r.admin_name ?? 'অজানা' },
    { key: 'action', header: 'কাজ', cell: (r) => <span className="font-medium text-ink">{actionLabel(r.action)}</span> },
    { key: 'target', header: 'বিষয়', cell: (r) => <Target r={r} /> },
  ];

  return (
    <>
      <PageHeader title="অডিট লগ" />
      <div className="mb-4 grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
        <Select label="অ্যাডমিন" value={f.admin} onChange={(admin) => set({ admin })} options={adminOptions} />
        <Select label="কাজ" value={f.action} onChange={(action) => set({ action })} options={ACTION_OPTIONS} />
        <DatePicker label="শুরুর তারিখ" value={f.from} onChange={(from) => set({ from })} />
        <DatePicker label="শেষ তারিখ" value={f.to} onChange={(to) => set({ to })} />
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
              onRowClick={setOpen}
              empty={
                <EmptyState
                  icon={ScrollText}
                  title={filtered ? 'কিছু পাওয়া যায়নি' : 'এখনো কোনো কাজ নেই'}
                  body={filtered ? 'ফিল্টার বদলে দেখুন।' : undefined}
                />
              }
              mobileCard={(r) => (
                <div className="space-y-1 p-4">
                  <p className="font-medium text-ink">{actionLabel(r.action)}</p>
                  <p className="text-[13px] text-soft">
                    {r.admin_name ?? 'অজানা'} · {fmtDateTime(r.created_at)}
                  </p>
                  <p className="text-sm">
                    <Target r={r} />
                  </p>
                </div>
              )}
            />
            <Pagination page={f.page} pageSize={PAGE_SIZE} total={q.data?.total ?? 0} onPage={(page) => set({ page })} />
          </>
        )}
      </div>
      <Drawer open={open !== null} onClose={() => setOpen(null)} side="right" title="কাজের বিস্তারিত" className="w-[min(440px,94vw)]">
        {open && <Detail r={open} />}
      </Drawer>
    </>
  );
}

export function AuditList() {
  return (
    <RequirePerm perm="audit.view">
      <List />
    </RequirePerm>
  );
}
