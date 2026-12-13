'use client';

import { useState } from 'react';
import { useMutation, useQueryClient } from '@tanstack/react-query';
import { AlertCircle } from 'lucide-react';
import { Button, Dialog, Input, Select, useToast } from '@/components/ui';
import { friendlyError } from '@/lib/errors';
import { normalizePhone } from '@/lib/phone';
import { addAdmin, type Role } from './api';

export function AddAdminDialog({ open, onClose, roles }: { open: boolean; onClose: () => void; roles: Role[] }) {
  // Remount per open so fields and errors start fresh.
  const [n, setN] = useState(0);
  const [was, setWas] = useState(false);
  if (open !== was) {
    setWas(open);
    if (open) setN((x) => x + 1);
  }
  return <Body key={n} open={open} onClose={onClose} roles={roles} />;
}

function Body({ open, onClose, roles }: { open: boolean; onClose: () => void; roles: Role[] }) {
  const qc = useQueryClient();
  const toast = useToast();
  const [phone, setPhone] = useState('');
  const [role, setRole] = useState('');
  const [errs, setErrs] = useState<{ phone?: string; role?: string; server?: string }>({});
  const m = useMutation({
    mutationFn: () => addAdmin(phone, role),
    onSuccess: async () => {
      await qc.invalidateQueries({ queryKey: ['team'] });
      toast.success('অ্যাডমিন যোগ হয়েছে');
      onClose();
    },
    onError: (e) => setErrs({ server: friendlyError(e) }),
  });

  function submit() {
    const next: typeof errs = {};
    if (!normalizePhone(phone)) next.phone = 'ফোন নম্বর ঠিক নয়';
    if (!role) next.role = 'রোল বাছুন';
    setErrs(next);
    if (next.phone || next.role) return;
    m.mutate();
  }

  return (
    <Dialog
      open={open}
      onClose={onClose}
      title="অ্যাডমিন যোগ করুন"
      description="যাঁকে যোগ করবেন তাঁর অ্যাপে আগে থেকে অ্যাকাউন্ট থাকতে হবে।"
      size="sm"
      dismissible={!m.isPending}
      footer={
        <>
          <Button variant="secondary" onClick={onClose} disabled={m.isPending}>
            বাতিল
          </Button>
          <Button onClick={submit} loading={m.isPending}>
            যোগ করুন
          </Button>
        </>
      }
    >
      <form
        className="flex flex-col gap-4 pb-36"
        onSubmit={(e) => {
          e.preventDefault();
          submit();
        }}
      >
        <Input label="ফোন নম্বর" value={phone} onChange={(e) => setPhone(e.target.value)} inputMode="tel" placeholder="০১৭১২-৩৪৫৬৭৮" error={errs.phone} autoComplete="off" />
        <div>
          <Select label="রোল" value={role} onChange={setRole} options={roles.map((r) => ({ value: r.id, label: r.name }))} />
          {errs.role && <p className="mt-1.5 text-[13px] text-bad">{errs.role}</p>}
        </div>
        {errs.server && (
          <p role="alert" className="flex items-start gap-2 rounded-lg bg-bad/10 px-3 py-2.5 text-sm text-bad">
            <AlertCircle className="mt-0.5 size-4 shrink-0" aria-hidden />
            {errs.server}
          </p>
        )}
      </form>
    </Dialog>
  );
}
