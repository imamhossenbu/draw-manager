'use client';

import { useState, type FormEvent } from 'react';
import { useRouter, useSearchParams } from 'next/navigation';
import { useQueryClient } from '@tanstack/react-query';
import { Eye, EyeOff } from 'lucide-react';
import { Button, Input } from '@/components/ui';
import { friendlyError } from '@/lib/errors';
import { normalizePhone, phoneToEmail } from '@/lib/phone';
import { supabase } from '@/lib/supabase';
import { ChangePasswordForm } from './change-password-form';
import { safeNext } from './redirect';

const WRONG = 'ফোন নম্বর বা পাসওয়ার্ড ভুল';

function loginMessage(e: { message?: string; status?: number }): string {
  const m = e.message ?? '';
  if (/banned/i.test(m)) return 'এই অ্যাকাউন্ট ব্লক করা আছে';
  if (/failed to fetch|network|load failed/i.test(m)) return friendlyError(e);
  return WRONG; // never surface Supabase's English text
}

export function LoginForm() {
  const router = useRouter();
  const params = useSearchParams();
  const qc = useQueryClient();
  const [phone, setPhone] = useState('');
  const [password, setPassword] = useState('');
  const [show, setShow] = useState(false);
  const [error, setError] = useState('');
  const [phoneError, setPhoneError] = useState('');
  const [busy, setBusy] = useState(false);
  const [mustChange, setMustChange] = useState(false);

  const proceed = () => router.replace(safeNext(params.get('next')));

  async function submit(e: FormEvent) {
    e.preventDefault();
    const normalized = normalizePhone(phone);
    setPhoneError('');
    setError('');
    if (!normalized) return setPhoneError('সঠিক মোবাইল নম্বর দিন');
    if (!password) return setError('পাসওয়ার্ড লিখুন');
    setBusy(true);
    try {
      const { data, error: signErr } = await supabase.auth.signInWithPassword({
        email: phoneToEmail(normalized),
        password,
      });
      if (signErr) return setError(loginMessage(signErr));

      const me = await supabase.rpc('admin_me');
      if (me.error) {
        await supabase.auth.signOut({ scope: 'local' });
        return setError(friendlyError(me.error));
      }
      if (!me.data) {
        await supabase.auth.signOut({ scope: 'local' });
        return setError('এই অ্যাকাউন্ট অ্যাডমিন নয়');
      }
      qc.clear();

      const uid = data?.user?.id;
      const prof = await supabase.from('profiles').select('must_change_password, full_name, phone').eq('id', uid).maybeSingle();
      if (prof.data?.must_change_password) return setMustChange(true);
      proceed();
    } catch (err) {
      setError(friendlyError(err));
    } finally {
      setBusy(false);
    }
  }

  if (mustChange) {
    return (
      <div>
        <h2 className="text-lg font-semibold text-ink">নতুন পাসওয়ার্ড বসান</h2>
        <p className="mt-1 mb-5 text-sm text-soft">আপনি অস্থায়ী পাসওয়ার্ড দিয়ে ঢুকেছেন। চালিয়ে যেতে নিজের পাসওয়ার্ড বসান।</p>
        <ChangePasswordForm onDone={proceed} />
      </div>
    );
  }

  return (
    <form onSubmit={submit} className="flex flex-col gap-4" noValidate>
      <Input
        label="মোবাইল নম্বর"
        inputMode="tel"
        autoComplete="username"
        placeholder="০১৭১২-৩৪৫৬৭৮"
        value={phone}
        onChange={(e) => setPhone(e.target.value)}
        error={phoneError || undefined}
      />
      <div className="relative">
        <Input
          label="পাসওয়ার্ড"
          type={show ? 'text' : 'password'}
          autoComplete="current-password"
          placeholder="আপনার পাসওয়ার্ড"
          value={password}
          onChange={(e) => setPassword(e.target.value)}
          error={error || undefined}
        />
        <button
          type="button"
          onClick={() => setShow((s) => !s)}
          aria-label={show ? 'পাসওয়ার্ড লুকান' : 'পাসওয়ার্ড দেখান'}
          className="absolute top-[26px] right-1 grid size-11 place-items-center rounded-lg text-soft hover:text-ink"
        >
          {show ? <EyeOff className="size-[18px]" aria-hidden /> : <Eye className="size-[18px]" aria-hidden />}
        </button>
      </div>
      <Button type="submit" loading={busy}>
        লগইন
      </Button>
    </form>
  );
}
