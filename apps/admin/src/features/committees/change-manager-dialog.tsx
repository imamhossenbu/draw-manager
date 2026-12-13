'use client';

import { useState } from 'react';
import { useMutation, useQueryClient } from '@tanstack/react-query';
import { Button, Dialog, Select, useToast } from '@/components/ui';
import { friendlyError } from '@/lib/errors';
import { bnDigits } from '@/lib/format';
import { changeManager, type ManagerCandidate } from './api';

export function ChangeManagerDialog({
  open,
  onClose,
  committeeId,
  committeeName,
  candidates,
}: {
  open: boolean;
  onClose: () => void;
  committeeId: string;
  committeeName: string;
  candidates: ManagerCandidate[];
}) {
  const qc = useQueryClient();
  const toast = useToast();
  const [userId, setUserId] = useState('');
  const m = useMutation({
    mutationFn: () => changeManager(committeeId, userId),
    onSuccess: async () => {
      await qc.invalidateQueries({ queryKey: ['committees'] });
      toast.success('ম্যানেজার বদলানো হয়েছে');
      onClose();
    },
  });
  const close = () => {
    if (m.isPending) return;
    m.reset();
    setUserId('');
    onClose();
  };
  const empty = candidates.length === 0;
  return (
    <Dialog
      open={open}
      onClose={close}
      title={`"${committeeName}"-এর ম্যানেজার বদলান`}
      description="নতুন ম্যানেজার হবেন কমিটির একজন অনুমোদিত সদস্য, যাঁর অ্যাপ আছে।"
      footer={
        <>
          <Button variant="secondary" onClick={close} disabled={m.isPending}>
            বাতিল
          </Button>
          <Button onClick={() => m.mutate()} loading={m.isPending} disabled={empty || !userId}>
            ম্যানেজার বদলান
          </Button>
        </>
      }
    >
      {empty ? (
        <p className="text-sm text-soft">অ্যাপ-ওয়ালা অনুমোদিত সদস্য নেই</p>
      ) : (
        <Select
          label="নতুন ম্যানেজার"
          placeholder="সদস্য বাছুন"
          value={userId}
          onChange={setUserId}
          options={candidates.map((c) => ({ value: c.user_id, label: c.phone ? `${c.display_name} · ${bnDigits(c.phone)}` : c.display_name }))}
        />
      )}
      {m.isError && (
        <p role="alert" className="mt-3 text-sm text-bad">
          {friendlyError(m.error)}
        </p>
      )}
    </Dialog>
  );
}
