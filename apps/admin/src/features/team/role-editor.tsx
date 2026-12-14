'use client';

import { useId, useState } from 'react';
import { useMutation, useQueryClient } from '@tanstack/react-query';
import { AlertCircle } from 'lucide-react';
import { Button, Dialog, Input, inputClass, useToast } from '@/components/ui';
import { useAdmin } from '@/features/auth/use-admin';
import { friendlyError } from '@/lib/errors';
import { PERMISSIONS, type PermissionKey } from '@/lib/permissions';
import { saveRole, type Role } from './api';

const DUP = 'এই নামে আগেই একটা role আছে';

/** `role` undefined = create. `roles` is the loaded list, for the duplicate-name check. */
export function RoleEditor({ open, onClose, role, roles }: { open: boolean; onClose: () => void; role?: Role; roles: Role[] }) {
  const [n, setN] = useState(0);
  const [was, setWas] = useState(false);
  if (open !== was) {
    setWas(open);
    if (open) setN((x) => x + 1);
  }
  return <Body key={n} open={open} onClose={onClose} role={role} roles={roles} />;
}

function Body({ open, onClose, role, roles }: { open: boolean; onClose: () => void; role?: Role; roles: Role[] }) {
  const { admin } = useAdmin();
  const qc = useQueryClient();
  const toast = useToast();
  const descId = useId();
  const [name, setName] = useState(role?.name ?? '');
  const [desc, setDesc] = useState(role?.description ?? '');
  const [perms, setPerms] = useState<Set<PermissionKey>>(new Set(role?.permissions ?? []));
  const [nameErr, setNameErr] = useState<string | null>(null);
  const [serverErr, setServerErr] = useState<string | null>(null);

  const m = useMutation({
    mutationFn: () =>
      saveRole({
        id: role?.id,
        name: name.trim(),
        description: desc.trim(),
        permissions: PERMISSIONS.map((p) => p.key).filter((k) => perms.has(k)),
      }),
    onSuccess: async () => {
      await qc.invalidateQueries({ queryKey: ['team'] });
      toast.success('role সংরক্ষণ হয়েছে');
      onClose();
    },
    onError: (e) => {
      if ((e as { code?: unknown } | null)?.code === '23505') setNameErr(DUP);
      else setServerErr(friendlyError(e));
    },
  });

  function submit() {
    setServerErr(null);
    const t = name.trim();
    const err =
      t.length === 0
        ? 'রোলের নাম লিখুন'
        : t.length > 40
          ? 'নাম ৪০ অক্ষরের বেশি হতে পারবে না'
          : roles.some((r) => r.id !== role?.id && r.name.trim().toLowerCase() === t.toLowerCase())
            ? DUP
            : null;
    setNameErr(err);
    if (!err) m.mutate();
  }

  const toggle = (k: PermissionKey) =>
    setPerms((s) => {
      const next = new Set(s);
      if (next.has(k)) next.delete(k);
      else next.add(k);
      return next;
    });

  return (
    <Dialog
      open={open}
      onClose={onClose}
      title={role ? `role সম্পাদনা: ${role.name}` : 'নতুন role'}
      size="lg"
      dismissible={!m.isPending}
      footer={
        <>
          <Button variant="secondary" onClick={onClose} disabled={m.isPending}>
            বাতিল
          </Button>
          <Button onClick={submit} loading={m.isPending}>
            সংরক্ষণ করুন
          </Button>
        </>
      }
    >
      <form
        className="flex flex-col gap-4"
        onSubmit={(e) => {
          e.preventDefault();
          submit();
        }}
      >
        <Input label="নাম" placeholder="যেমন: সাপোর্ট টিম" value={name} onChange={(e) => setName(e.target.value)} error={nameErr ?? undefined} autoComplete="off" />
        <div className="flex flex-col gap-1.5">
          <label htmlFor={descId} className="text-sm font-medium text-ink">
            বিবরণ
          </label>
          <textarea id={descId} rows={2} placeholder="এই রোলের লোক কী কাজ করবেন (ঐচ্ছিক)" value={desc} onChange={(e) => setDesc(e.target.value)} className={`${inputClass()} h-auto py-2`} />
        </div>
        <fieldset className="flex flex-col gap-1">
          <legend className="mb-1 text-sm font-medium text-ink">অনুমতি</legend>
          {PERMISSIONS.map((p) => {
            const locked = !admin?.is_super && !admin?.permissions.includes(p.key);
            return (
              <label
                key={p.key}
                className={`flex min-h-11 items-start gap-3 rounded-lg px-2 py-2 ${locked ? 'opacity-60' : 'cursor-pointer hover:bg-band/60'}`}
              >
                <input
                  type="checkbox"
                  checked={perms.has(p.key)}
                  disabled={locked}
                  onChange={() => toggle(p.key)}
                  className="mt-0.5 size-5 shrink-0 accent-teal"
                />
                <span className="min-w-0 text-sm">
                  <span className="block font-medium text-ink">{p.label}</span>
                  <span className="block text-[13px] text-soft">{p.help}</span>
                  {locked && <span className="block text-[13px] text-warn">আপনার নিজের এই অনুমতি নেই</span>}
                </span>
              </label>
            );
          })}
        </fieldset>
        {serverErr && (
          <p role="alert" className="flex items-start gap-2 rounded-lg bg-bad/10 px-3 py-2.5 text-sm text-bad">
            <AlertCircle className="mt-0.5 size-4 shrink-0" aria-hidden />
            {serverErr}
          </p>
        )}
      </form>
    </Dialog>
  );
}
