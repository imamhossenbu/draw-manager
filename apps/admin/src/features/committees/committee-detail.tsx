'use client';

import Link from 'next/link';
import { useSearchParams } from 'next/navigation';
import { useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { ArrowLeft, Landmark } from 'lucide-react';
import { Button, Card, ConfirmDialog, EmptyState, Skeleton, Tabs, useToast } from '@/components/ui';
import { PageHeader } from '@/components/layout/page-header';
import { Can, RequirePerm } from '@/features/auth/can';
import { friendlyError } from '@/lib/errors';
import { bnDigits, fmtDate, money } from '@/lib/format';
import { ActivityTab } from './activity-tab';
import { MODE_LABEL, getCommittee, setCommitteeBlocked } from './api';
import { CancelledTab } from './cancelled-tab';
import { ChangeManagerDialog } from './change-manager-dialog';
import { StatusBadges } from './committee-list';
import { MembersTab } from './members-tab';
import { PaymentsTab } from './payments-tab';
import { RoundsTab } from './rounds-tab';

const BackLink = () => (
  <Link href="/committees" className="mb-4 inline-flex items-center gap-1.5 text-sm text-teal-dark hover:underline">
    <ArrowLeft className="size-4" aria-hidden />
    কমিটির তালিকা
  </Link>
);

function NotFound() {
  return (
    <>
      <PageHeader title="কমিটি" />
      <EmptyState icon={Landmark} title="কমিটি পাওয়া যায়নি" action={<BackLink />} />
    </>
  );
}

function Detail() {
  const id = useSearchParams().get('id') ?? '';
  const qc = useQueryClient();
  const toast = useToast();
  const [tab, setTab] = useState('members');
  const [blockOpen, setBlockOpen] = useState(false);
  const [mgrOpen, setMgrOpen] = useState(false);
  const q = useQuery({
    queryKey: ['committees', 'detail', id],
    queryFn: () => getCommittee(id),
    enabled: Boolean(id),
    retry: (n, e) => (e as { hint?: string })?.hint !== 'NOT_FOUND' && n < 1,
  });
  const block = useMutation({
    mutationFn: (blocked: boolean) => setCommitteeBlocked(id, blocked),
    onSuccess: async (_d, blocked) => {
      await qc.invalidateQueries({ queryKey: ['committees'] });
      toast.success(blocked ? 'কমিটি block করা হয়েছে' : 'কমিটি unblock করা হয়েছে');
    },
  });

  if (!id) return <NotFound />;
  if (q.isError) {
    if ((q.error as { hint?: string })?.hint === 'NOT_FOUND') return <NotFound />;
    return (
      <>
        <PageHeader title="কমিটি" />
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
        <PageHeader title="কমিটি" />
        <Skeleton className="h-32 w-full" />
        <Skeleton className="mt-4 h-64 w-full" />
      </>
    );
  }
  const { committee: c, members, rounds, cancelled, manager_candidates } = q.data;

  return (
    <>
      <PageHeader
        title={c.name}
        description={<StatusBadges status={c.status} blocked={c.is_blocked} />}
        actions={
          <Can perm="committees.block">
            {c.is_blocked ? (
              <Button variant="secondary" loading={block.isPending} onClick={() => block.mutate(false, { onError: (e) => toast.error(friendlyError(e)) })}>
                Unblock করুন
              </Button>
            ) : (
              <Button variant="danger" onClick={() => setBlockOpen(true)}>
                Block করুন
              </Button>
            )}
          </Can>
        }
      />
      <BackLink />
      <Card title="পরিচিতি" className="mb-5">
        <dl className="grid gap-x-8 gap-y-3 text-[15px] sm:grid-cols-2 lg:grid-cols-3">
          <Item k="জয়েন কোড" v={c.join_code} />
          <Item k="কিস্তির ধরন" v={MODE_LABEL[c.kisti_mode] ?? c.kisti_mode} />
          <Item k="কিস্তি" v={money(c.installment)} />
          <Item k="ড্রের পরিমাণ" v={money(c.draw_amount)} />
          <Item k="তৈরি" v={fmtDate(c.created_at)} />
          <Item k="শুরু" v={c.started_at ? fmtDate(c.started_at) : '—'} />
          <div>
            <dt className="text-soft">ম্যানেজার</dt>
            <dd className="flex flex-wrap items-center gap-x-3 text-ink">
              <span>
                {c.manager_name ?? '—'}
                {c.manager_phone ? ` · ${bnDigits(c.manager_phone)}` : ''}
              </span>
              <Can perm="committees.set_manager">
                <Button size="sm" variant="secondary" onClick={() => setMgrOpen(true)}>
                  ম্যানেজার বদলান
                </Button>
              </Can>
            </dd>
          </div>
        </dl>
      </Card>

      <Tabs
        label="কমিটির তথ্য"
        value={tab}
        onChange={setTab}
        items={[
          { value: 'members', label: 'সদস্য', count: members.length },
          { value: 'rounds', label: 'রাউন্ড', count: rounds.length },
          { value: 'payments', label: 'কিস্তি' },
          { value: 'cancelled', label: 'বাতিল ড্র', count: cancelled.length },
          { value: 'activity', label: 'কাজের লগ' },
        ]}
      />
      <div className="mt-4 overflow-hidden rounded-xl border border-line bg-white">
        {tab === 'members' && <MembersTab members={members} />}
        {tab === 'rounds' && <RoundsTab rounds={rounds} />}
        {tab === 'payments' && <PaymentsTab id={id} rounds={rounds} />}
        {tab === 'cancelled' && <CancelledTab rows={cancelled} />}
        {tab === 'activity' && <ActivityTab id={id} />}
      </div>

      <ConfirmDialog
        open={blockOpen}
        title={`"${c.name}" block করবেন?`}
        body="কমিটি সবার জন্য শুধু-দেখা হয়ে যাবে: ড্র, কিস্তি লেখা, যোগ দেওয়া বন্ধ।"
        confirmLabel="Block করুন"
        tone="danger"
        onConfirm={() => block.mutateAsync(true)}
        onClose={() => setBlockOpen(false)}
      />
      <ChangeManagerDialog
        open={mgrOpen}
        onClose={() => setMgrOpen(false)}
        committeeId={c.id}
        committeeName={c.name}
        candidates={manager_candidates}
      />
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

export function CommitteeDetailView() {
  return (
    <RequirePerm perm="committees.view">
      <Detail />
    </RequirePerm>
  );
}
