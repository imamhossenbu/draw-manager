'use client';

import { useState } from 'react';
import { useMutation, useQueryClient } from '@tanstack/react-query';
import { AlertCircle, UserPlus, Users } from 'lucide-react';
import { Button, ConfirmDialog, DataTable, Dialog, EmptyState, Select, StatusBadge, useToast, type Column } from '@/components/ui';
import { useAdmin } from '@/features/auth/use-admin';
import { localPhone } from '@/features/users/phone-display';
import { friendlyError } from '@/lib/errors';
import { fmtDate } from '@/lib/format';
import { normalizePhone } from '@/lib/phone';
import { AddAdminDialog } from './add-admin-dialog';
import { removeAdmin, updateAdmin, type Role, type TeamMember } from './api';
import { assignableRoles, canActOnMember } from './rules';

type Kind = 'add' | 'role' | 'toggle' | 'remove' | null;

function RoleDialog({ m, roles, onClose }: { m: TeamMember; roles: Role[]; onClose: () => void }) {
  const qc = useQueryClient();
  const toast = useToast();
  const [role, setRole] = useState(m.role_id);
  const [err, setErr] = useState<string | null>(null);
  const mut = useMutation({
    mutationFn: () => updateAdmin(m.user_id, role === m.role_id ? null : role, null),
    onSuccess: async () => {
      await qc.invalidateQueries({ queryKey: ['team'] });
      toast.success('রোল বদলানো হয়েছে');
      onClose();
    },
    onError: (e) => setErr(friendlyError(e)),
  });
  return (
    <Dialog
      open
      onClose={onClose}
      title={`${m.full_name}-এর রোল বদলান`}
      size="sm"
      dismissible={!mut.isPending}
      footer={
        <>
          <Button variant="secondary" onClick={onClose} disabled={mut.isPending}>
            বাতিল
          </Button>
          <Button onClick={() => mut.mutate()} loading={mut.isPending} disabled={role === m.role_id}>
            সংরক্ষণ করুন
          </Button>
        </>
      }
    >
      <div className="flex flex-col gap-4 pb-36">
        <Select label="রোল" value={role} onChange={setRole} options={roles.map((r) => ({ value: r.id, label: r.name }))} />
        {err && (
          <p role="alert" className="flex items-start gap-2 rounded-lg bg-bad/10 px-3 py-2.5 text-sm text-bad">
            <AlertCircle className="mt-0.5 size-4 shrink-0" aria-hidden />
            {err}
          </p>
        )}
      </div>
    </Dialog>
  );
}

export function AdminsTab({ team, roles }: { team: TeamMember[]; roles: Role[] }) {
  const { admin } = useAdmin();
  const qc = useQueryClient();
  const toast = useToast();
  const [kind, setKind] = useState<Kind>(null);
  // Kept after close so a dialog's text doesn't blank while it animates out.
  const [member, setMember] = useState<TeamMember | null>(null);
  const close = () => setKind(null);
  const openFor = (k: Exclude<Kind, 'add' | null>, m: TeamMember) => {
    setMember(m);
    setKind(k);
  };
  if (!admin) return null;

  const mine = assignableRoles(admin, roles);
  const refresh = () => qc.invalidateQueries({ queryKey: ['team'] });

  const actions = (m: TeamMember) => {
    if (!canActOnMember(admin, m, roles)) return <span className="text-soft">—</span>;
    const off = m.disabled_at !== null;
    return (
      <span className="flex flex-wrap gap-2">
        <Button size="sm" variant="secondary" aria-label={`রোল বদলান: ${m.full_name}`} onClick={() => openFor('role', m)}>
          রোল বদলান
        </Button>
        <Button size="sm" variant="secondary" aria-label={`${off ? 'সক্রিয় করুন' : 'নিষ্ক্রিয় করুন'}: ${m.full_name}`} onClick={() => openFor('toggle', m)}>
          {off ? 'সক্রিয় করুন' : 'নিষ্ক্রিয় করুন'}
        </Button>
        <Button size="sm" variant="ghost" className="text-bad" aria-label={`সরান: ${m.full_name}`} onClick={() => openFor('remove', m)}>
          সরান
        </Button>
      </span>
    );
  };

  const status = (m: TeamMember) =>
    m.disabled_at ? <StatusBadge tone="gray">নিষ্ক্রিয়</StatusBadge> : <StatusBadge tone="green">সক্রিয়</StatusBadge>;
  const phoneOf = (m: TeamMember) => (m.phone ? localPhone(m.phone) : '—');

  const columns: Column<TeamMember>[] = [
    { key: 'name', header: 'নাম', cell: (m) => <span className="font-medium text-ink">{m.full_name}{m.user_id === admin.user_id && <span className="ml-2 text-[13px] font-normal text-soft">(আপনি)</span>}</span> },
    { key: 'phone', header: 'ফোন', cell: (m) => <span className="tabular-nums">{phoneOf(m)}</span> },
    { key: 'role', header: 'রোল', cell: (m) => m.role_name },
    { key: 'status', header: 'অবস্থা', cell: status },
    { key: 'by', header: 'যোগ করেছেন', cell: (m) => m.invited_by_name ?? '—' },
    { key: 'since', header: 'কবে থেকে', cell: (m) => fmtDate(m.created_at) },
    { key: 'actions', header: '', cell: actions },
  ];

  const target = member;
  const phoneNorm = (s: string) => normalizePhone(s) ?? s.trim();

  return (
    <>
      <div className="mb-3 flex justify-end">
        <Button icon={UserPlus} onClick={() => setKind('add')}>
          অ্যাডমিন যোগ করুন
        </Button>
      </div>
      <div className="overflow-hidden rounded-xl border border-line bg-white">
        <DataTable
          columns={columns}
          rows={team}
          loading={false}
          rowKey={(m) => m.user_id}
          empty={<EmptyState icon={Users} title="এখনো কোনো অ্যাডমিন নেই" />}
          mobileCard={(m) => (
            <div className="space-y-2 p-4">
              <div className="flex items-start justify-between gap-2">
                <span className="font-medium text-ink">{m.full_name}</span>
                {status(m)}
              </div>
              <p className="text-[13px] text-soft">
                {phoneOf(m)} · {m.role_name}
              </p>
              {actions(m)}
            </div>
          )}
        />
      </div>

      <AddAdminDialog open={kind === 'add'} onClose={close} roles={mine} />
      {kind === 'role' && member && (
        <RoleDialog
          key={member.user_id}
          m={member}
          // The current role stays listed even when the caller could not assign it.
          roles={mine.some((r) => r.id === member.role_id) ? mine : [...roles.filter((r) => r.id === member.role_id), ...mine]}
          onClose={close}
        />
      )}
      <ConfirmDialog
        open={kind === 'toggle'}
        title={target ? `${target.full_name}-কে ${target.disabled_at ? 'সক্রিয়' : 'নিষ্ক্রিয়'} করবেন?` : ''}
        body={target?.disabled_at ? 'আবার panel-এ ঢুকতে ও কাজ করতে পারবেন।' : 'panel-এ ঢুকতে বা কোনো কাজ করতে পারবেন না। পরে আবার সক্রিয় করা যাবে।'}
        confirmLabel={target?.disabled_at ? 'সক্রিয় করুন' : 'নিষ্ক্রিয় করুন'}
        tone={target?.disabled_at ? 'default' : 'danger'}
        onConfirm={async () => {
          await updateAdmin(target!.user_id, null, target!.disabled_at === null);
          await refresh();
          toast.success('অবস্থা বদলানো হয়েছে');
        }}
        onClose={close}
      />
      <ConfirmDialog
        open={kind === 'remove'}
        title={target ? `${target.full_name}-কে অ্যাডমিন থেকে সরাবেন?` : ''}
        body="ইনি আর panel-এ ঢুকতে পারবেন না। অ্যাপের অ্যাকাউন্ট থাকবে।"
        confirmLabel="সরান"
        tone="danger"
        typeToConfirm={target ? (target.phone ? localPhone(target.phone) : target.full_name) : undefined}
        normalize={phoneNorm}
        onConfirm={async () => {
          await removeAdmin(target!.user_id);
          await refresh();
          toast.success('অ্যাডমিন সরানো হয়েছে');
        }}
        onClose={close}
      />
    </>
  );
}
