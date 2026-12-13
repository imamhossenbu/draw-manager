'use client';

import { useState } from 'react';
import { useQueryClient } from '@tanstack/react-query';
import { AlertCircle } from 'lucide-react';
import { Button, Dialog, useToast } from '@/components/ui';
import { friendlyError } from '@/lib/errors';
import { resetPassword } from './api';

/**
 * One dialog, two steps (confirm -> show). The password lives only in this component's state
 * and is cleared the moment the dialog closes. Never cached, logged or put in a URL.
 */
export function TempPasswordDialog({
  open,
  onClose,
  userId,
  userName,
}: {
  open: boolean;
  onClose: () => void;
  userId: string;
  userName: string;
}) {
  const toast = useToast();
  const qc = useQueryClient();
  const [password, setPassword] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  function close() {
    // refresh the detail (must_change_password) only now, never while the password is on screen
    if (password !== null) void qc.invalidateQueries({ queryKey: ['users'] });
    setPassword(null);
    setError(null);
    onClose();
  }

  async function generate() {
    setBusy(true);
    setError(null);
    try {
      setPassword(await resetPassword(userId));
    } catch (e) {
      setError(friendlyError(e));
    } finally {
      setBusy(false);
    }
  }

  async function copy() {
    if (!password) return;
    try {
      await navigator.clipboard.writeText(password);
      toast.success('কপি হয়েছে');
    } catch {
      toast.error('কপি করা যায়নি, পাসওয়ার্ড নির্বাচন করে কপি করুন');
    }
  }

  const showing = password !== null;
  return (
    <Dialog
      open={open}
      onClose={close}
      dismissible={!busy}
      size="sm"
      title={showing ? `${userName}-এর অস্থায়ী পাসওয়ার্ড` : `${userName}-এর অস্থায়ী পাসওয়ার্ড দেবেন?`}
      description={
        showing
          ? undefined
          : `${userName}-এর নিজের নম্বর থেকে যোগাযোগ আর কমিটি মিলিয়েছেন তো? পুরনো পাসওয়ার্ড আর কাজ করবে না, সব device থেকে বের হয়ে যাবে।`
      }
      footer={
        showing ? (
          <>
            <Button variant="secondary" onClick={copy}>
              কপি করুন
            </Button>
            <Button onClick={close}>দেওয়া হয়েছে</Button>
          </>
        ) : (
          <>
            <Button variant="secondary" onClick={close} disabled={busy}>
              বাতিল
            </Button>
            <Button onClick={generate} loading={busy}>
              অস্থায়ী পাসওয়ার্ড বানান
            </Button>
          </>
        )
      }
    >
      {showing ? (
        <div className="flex flex-col gap-3">
          <code className="block rounded-lg bg-bg px-4 py-3 text-center font-mono text-2xl tracking-wider break-all text-ink ring-1 ring-line select-all">
            {password}
          </code>
          <p className="text-sm text-muted">এটা আর দেখা যাবে না — এখনই ইউজারকে দিন</p>
        </div>
      ) : (
        error && (
          <p role="alert" className="flex items-start gap-2 rounded-lg bg-bad/10 px-3 py-2.5 text-sm text-bad">
            <AlertCircle className="mt-0.5 size-4 shrink-0" aria-hidden />
            {error}
          </p>
        )
      )}
    </Dialog>
  );
}
