'use client';

import Link from 'next/link';
import { useSearchParams } from 'next/navigation';
import { useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { ArrowLeft, Users } from 'lucide-react';
import { Button, Card, ConfirmDialog, EmptyState, Skeleton, StatusBadge, useToast } from '@/components/ui';
import { PageHeader } from '@/components/layout/page-header';
import { RequirePerm, useCan } from '@/features/auth/can';
import { useAdmin } from '@/features/auth/use-admin';
import { STATUS_LABEL } from '@/features/committees/api';
import { friendlyError } from '@/lib/errors';
import { bnDigits, fmtDate, fmtDateTime, relTime } from '@/lib/format';
import { Avatar } from './avatar';
import { getUser, logoutEverywhere, setUserBlocked } from './api';
import { BlockUserDialog } from './block-user-dialog';
import { phoneOrDash } from './phone-display';
import { TempPasswordDialog } from './temp-password-dialog';
import { UserBadges } from './user-list';

const BackLink = () => (
  <Link href="/users" className="mb-4 inline-flex items-center gap-1.5 text-sm text-teal-dark hover:underline">
    <ArrowLeft className="size-4" aria-hidden />
    ইউজারের তালিকা
  </Link>
);

function NotFound() {
  return (
    <>
      <PageHeader title="ইউজার" />
      <EmptyState icon={Users} title="ইউজার পাওয়া যায়নি" action={<BackLink />} />
    </>
  );
}

const ROLE_LABEL: Record<string, string> = { manager: 'ম্যানেজার', member: 'সদস্য' };

function Detail() {
  const id = useSearchParams().get('id') ?? '';
  const qc = useQueryClient();
  const toast = useToast();
  const { admin: me } = useAdmin();
  const canReset = useCan('users.reset_password');
  const canBlock = useCan('users.block');
  const [pwOpen, setPwOpen] = useState(false);
  const [blockOpen, setBlockOpen] = useState(false);
  const [logoutOpen, setLogoutOpen] = useState(false);
  const q = useQuery({
    queryKey: ['users', 'detail', id],
    queryFn: () => getUser(id),
    enabled: Boolean(id),
    retry: (n, e) => (e as { hint?: string })?.hint !== 'NOT_FOUND' && n < 1,
  });
  const block = useMutation({
    mutationFn: (blocked: boolean) => setUserBlocked(id, blocked),
    onSuccess: async (_d, blocked) => {
      await qc.invalidateQueries({ queryKey: ['users'] });
      toast.success(blocked ? 'ইউজার block করা হয়েছে' : 'ইউজার unblock করা হয়েছে');
    },
  });

  if (!id) return <NotFound />;
  if (q.isError && !q.data) {
    if ((q.error as { hint?: string })?.hint === 'NOT_FOUND') return <NotFound />;
    return (
      <>
        <PageHeader title="ইউজার" />
        <div className="flex flex-col items-center gap-3 px-6 py-10 text-center">
          <p className="text-sm text-bad">{friendlyError(q.error)}</p>
          <Button variant="secondary" onClick={() => q.refetch()}>
            আবার চেষ্টা করুন
          </Button>
        </div>
      </>
    );
  }
  if (!q.data) {
    return (
      <>
        <PageHeader title="ইউজার" />
        <Skeleton className="h-32 w-full" />
        <Skeleton className="mt-4 h-64 w-full" />
      </>
    );
  }

  const { profile: p, admin, committees, managed_active, last_seen, app_version, deletion } = q.data;
  const isSelf = me?.user_id === p.id;
  const adminLocked = admin !== null && !me?.is_super;
  const showDanger = !isSelf && (canReset || canBlock);

  return (
    <>
      <PageHeader
        title={p.full_name}
        description={<UserBadges blocked={p.is_blocked} admin={admin !== null} deleting={deletion !== null} />}
      />
      <BackLink />
      <Card title="পরিচিতি" className="mb-5">
        <Avatar name={p.full_name} url={p.avatar_url} className="mb-4 size-16 text-2xl" />
        <dl className="grid gap-x-8 gap-y-3 text-[15px] sm:grid-cols-2 lg:grid-cols-3">
          <Item k="ফোন" v={phoneOrDash(p.phone)} />
          <Item k="ইমেইল" v={p.email ? `${p.email}${p.email_verified ? '' : ' (যাচাই হয়নি)'}` : '—'} />
          <Item k="যোগ দিয়েছেন" v={fmtDate(p.created_at)} />
          <Item k="শেষ দেখা" v={last_seen ? `${relTime(last_seen)} · ${fmtDateTime(last_seen)}` : '—'} />
          <Item k="অ্যাপ ভার্সন" v={app_version ? bnDigits(app_version) : '—'} />
          {admin && <Item k="অ্যাডমিন রোল" v={admin.role_name + (admin.disabled_at ? ' (বন্ধ)' : '')} />}
          {p.must_change_password && <Item k="পাসওয়ার্ড" v="অস্থায়ী, বদলাতে হবে" />}
          {deletion && (
            <Item k="মোছার অনুরোধ" v={`${fmtDate(deletion.requested_at)} · মুছে যাবে ${fmtDate(deletion.purge_after)}`} />
          )}
        </dl>
      </Card>

      <Card title="কমিটি" description={`${bnDigits(committees.length)}টি`} padded={false} className="mb-5">
        {committees.length === 0 ? (
          <p className="px-5 py-6 text-sm text-soft">কোনো কমিটিতে নেই</p>
        ) : (
          <ul className="divide-y divide-line">
            {committees.map((c) => (
              <li key={c.committee_id} className="flex flex-wrap items-center justify-between gap-2 px-5 py-3 text-[15px]">
                <Link href={`/committees/view?id=${encodeURIComponent(c.committee_id)}`} className="font-medium text-teal-dark hover:underline">
                  {c.name}
                </Link>
                <span className="flex flex-wrap items-center gap-2 text-sm text-soft">
                  {ROLE_LABEL[c.role] ?? c.role} · শেয়ার {bnDigits(c.shares)}
                  <StatusBadge tone={c.status === 'running' ? 'green' : c.status === 'setup' ? 'amber' : 'gray'}>
                    {STATUS_LABEL[c.status] ?? c.status}
                  </StatusBadge>
                </span>
              </li>
            ))}
          </ul>
        )}
      </Card>

      {showDanger && (
        <Card title="বিপদ অঞ্চল" tone="danger">
          {adminLocked && <p className="mb-3 text-sm text-muted">অ্যাডমিন অ্যাকাউন্টে শুধু Super Admin এটা করতে পারেন</p>}
          <div className="flex flex-wrap gap-3">
            {canReset && (
              <>
                <Button variant="secondary" disabled={adminLocked} onClick={() => setPwOpen(true)}>
                  অস্থায়ী পাসওয়ার্ড দিন
                </Button>
                <Button variant="secondary" disabled={adminLocked} onClick={() => setLogoutOpen(true)}>
                  সব device থেকে লগআউট
                </Button>
              </>
            )}
            {canBlock &&
              (p.is_blocked ? (
                <Button
                  variant="secondary"
                  disabled={adminLocked}
                  loading={block.isPending}
                  onClick={() => block.mutate(false, { onError: (e) => toast.error(friendlyError(e)) })}
                >
                  Unblock করুন
                </Button>
              ) : (
                <Button variant="danger" disabled={adminLocked} onClick={() => setBlockOpen(true)}>
                  Block করুন
                </Button>
              ))}
          </div>
        </Card>
      )}

      <TempPasswordDialog open={pwOpen} onClose={() => setPwOpen(false)} userId={p.id} userName={p.full_name} />
      <ConfirmDialog
        open={logoutOpen}
        title={`${p.full_name}-কে সব device থেকে লগআউট করাবেন?`}
        body="এই ইউজার সব device-এ বের হয়ে যাবেন, আবার লগইন করতে হবে।"
        confirmLabel="লগআউট করান"
        tone="danger"
        onConfirm={async () => {
          await logoutEverywhere(p.id);
          await qc.invalidateQueries({ queryKey: ['users'] });
          toast.success('সব device থেকে লগআউট করানো হয়েছে');
        }}
        onClose={() => setLogoutOpen(false)}
      />
      {p.phone && (
        <BlockUserDialog
          open={blockOpen}
          onClose={() => setBlockOpen(false)}
          name={p.full_name}
          phone={p.phone}
          managed={managed_active}
          onConfirm={() => block.mutateAsync(true)}
        />
      )}
    </>
  );
}

function Item({ k, v }: { k: string; v: string }) {
  return (
    <div>
      <dt className="text-soft">{k}</dt>
      <dd className="text-ink">{v}</dd>
    </div>
  );
}

export function UserDetailView() {
  return (
    <RequirePerm perm="users.view">
      <Detail />
    </RequirePerm>
  );
}
