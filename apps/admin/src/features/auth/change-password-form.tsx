'use client';

import { useState, type FormEvent } from 'react';
import { Button, Input, useToast } from '@/components/ui';
import { friendlyError } from '@/lib/errors';
import { supabase } from '@/lib/supabase';

/** New password (min 6, confirmed) via auth.updateUser, then clears the must-change flag. */
export function ChangePasswordForm({ onDone, submitLabel = 'পাসওয়ার্ড বদলান' }: { onDone?: () => void; submitLabel?: string }) {
  const toast = useToast();
  const [pw, setPw] = useState('');
  const [again, setAgain] = useState('');
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);

  async function submit(e: FormEvent) {
    e.preventDefault();
    if (pw.length < 6) return setError('পাসওয়ার্ড কমপক্ষে ৬ অক্ষরের হতে হবে');
    if (pw !== again) return setError('দুটো পাসওয়ার্ড মিলছে না');
    setError('');
    setBusy(true);
    try {
      const { error: upErr } = await supabase.auth.updateUser({ password: pw });
      if (upErr) throw upErr;
      const { error: markErr } = await supabase.rpc('mark_password_changed');
      if (markErr) throw markErr;
      setPw('');
      setAgain('');
      toast.success('পাসওয়ার্ড বদলানো হয়েছে');
      onDone?.();
    } catch (err) {
      setError(friendlyError(err));
    } finally {
      setBusy(false);
    }
  }

  return (
    <form onSubmit={submit} className="flex flex-col gap-4" noValidate>
      <Input label="নতুন পাসওয়ার্ড" placeholder="কমপক্ষে ৬ অক্ষর" type="password" autoComplete="new-password" value={pw} onChange={(e) => setPw(e.target.value)} />
      <Input label="আবার লিখুন" placeholder="একই পাসওয়ার্ড আবার দিন" type="password" autoComplete="new-password" value={again} onChange={(e) => setAgain(e.target.value)} error={error || undefined} />
      <Button type="submit" loading={busy}>
        {submitLabel}
      </Button>
    </form>
  );
}
