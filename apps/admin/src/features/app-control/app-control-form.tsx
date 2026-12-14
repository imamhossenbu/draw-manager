'use client';

import { useMutation, useQueryClient } from '@tanstack/react-query';
import { useState, type ReactNode } from 'react';
import { Button, Card, ConfirmDialog, Input, inputClass, useToast } from '@/components/ui';
import { cn } from '@/components/ui/cn';
import { friendlyError } from '@/lib/errors';
import { enDigits, fmtDateTime } from '@/lib/format';
import { getAppConfig, updateAppConfig, validateVersions, type AppConfig, type AppConfigInput } from './api';
import { UntilPicker } from './until-picker';

export const CONFIG_KEY = ['app-config'];

const s = (v: string | null) => v ?? '';
const n = (v: string) => (v.trim() === '' ? null : v.trim());
const ms = (v: string | null) => (v ? new Date(v).getTime() : null);

function Switch({ checked, onChange, label, hint }: { checked: boolean; onChange: (v: boolean) => void; label: string; hint?: string }) {
  return (
    <div className="flex items-center justify-between gap-4">
      <div>
        <p className="text-sm font-medium text-ink">{label}</p>
        {hint && <p className="text-[13px] text-soft">{hint}</p>}
      </div>
      <button
        type="button"
        role="switch"
        aria-checked={checked}
        aria-label={label}
        onClick={() => onChange(!checked)}
        className="grid h-11 w-14 shrink-0 place-items-center rounded-lg outline-none focus-visible:ring-2 focus-visible:ring-teal/40"
      >
        <span className={cn('relative h-6 w-11 rounded-full transition-colors duration-150', checked ? 'bg-teal' : 'bg-soft/40')}>
          <span
            className={cn(
              'absolute top-0.5 left-0.5 size-5 rounded-full bg-white shadow transition-transform duration-150 motion-reduce:transition-none',
              checked && 'translate-x-5',
            )}
          />
        </span>
      </button>
    </div>
  );
}

function Section({ title, children }: { title: string; children: ReactNode }) {
  return (
    <Card title={title}>
      <div className="flex flex-col gap-4">{children}</div>
    </Card>
  );
}

export function AppControlForm({ config: server }: { config: AppConfig }) {
  const qc = useQueryClient();
  const toast = useToast();
  const [config, setBase] = useState(server);
  const [latest, setLatest] = useState(config.latest_version);
  const [min, setMin] = useState(config.min_version);
  const [soft, setSoft] = useState(config.soft_update);
  const [maint, setMaint] = useState(config.maintenance);
  const [msg, setMsg] = useState(s(config.maintenance_message));
  const [until, setUntil] = useState<string | null>(config.maintenance_until);
  const [wa, setWa] = useState(s(config.support_whatsapp));
  const [email, setEmail] = useState(s(config.support_email));
  const [privacy, setPrivacy] = useState(s(config.privacy_url));
  const [terms, setTerms] = useState(s(config.terms_url));
  const [confirming, setConfirming] = useState(false);

  function load(c: AppConfig) {
    setBase(c);
    setLatest(c.latest_version);
    setMin(c.min_version);
    setSoft(c.soft_update);
    setMaint(c.maintenance);
    setMsg(s(c.maintenance_message));
    setUntil(c.maintenance_until);
    setWa(s(c.support_whatsapp));
    setEmail(s(c.support_email));
    setPrivacy(s(c.privacy_url));
    setTerms(s(c.terms_url));
  }

  const input: AppConfigInput = {
    latest_version: enDigits(latest.trim()),
    min_version: enDigits(min.trim()),
    soft_update: soft,
    maintenance: maint,
    maintenance_message: n(msg),
    maintenance_until: until,
    support_whatsapp: n(enDigits(wa)),
    support_email: n(email),
    privacy_url: n(privacy),
    terms_url: n(terms),
  };
  const changed =
    input.latest_version !== config.latest_version ||
    input.min_version !== config.min_version ||
    soft !== config.soft_update ||
    maint !== config.maintenance ||
    input.maintenance_message !== n(s(config.maintenance_message)) ||
    ms(until) !== ms(config.maintenance_until) ||
    input.support_whatsapp !== n(s(config.support_whatsapp)) ||
    input.support_email !== n(s(config.support_email)) ||
    input.privacy_url !== n(s(config.privacy_url)) ||
    input.terms_url !== n(s(config.terms_url));

  // The server copy moved on (another admin saved): adopt it if we have no edits, else warn.
  const stale = server.updated_at !== config.updated_at;
  if (stale && !changed) load(server);

  const errors = validateVersions(input.latest_version, input.min_version);
  const save = useMutation({
    mutationFn: () => updateAppConfig(input),
    onSuccess: async () => {
      toast.success('সেভ হয়েছে');
      // Reset to what was stored, only because of our own save.
      load(await qc.fetchQuery({ queryKey: CONFIG_KEY, queryFn: getAppConfig, staleTime: 0 }));
    },
    onError: (e) => toast.error(friendlyError(e)),
  });

  function submit() {
    if (!changed || errors.latest || errors.min) return;
    if (maint && !config.maintenance) setConfirming(true);
    else save.mutate();
  }

  return (
    <form
      className="space-y-5"
      onSubmit={(e) => {
        e.preventDefault();
        submit();
      }}
    >
      {stale && changed && (
        <div role="status" className="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-warn/40 bg-warn/10 px-4 py-3 text-sm text-ink">
          <span>অন্য একজন অ্যাডমিন এইমাত্র সেটিংস বদলেছেন</span>
          <Button variant="secondary" size="sm" onClick={() => load(server)}>
            নতুনটা দেখুন
          </Button>
        </div>
      )}
      <Section title="অ্যাপ ভার্সন">
        <div className="grid gap-4 sm:grid-cols-2">
          <Input label="সর্বশেষ ভার্সন" value={latest} onChange={(e) => setLatest(e.target.value)} error={errors.latest} placeholder="১.২.০" hint="তিন ভাগে, যেমন ১.২.০" inputMode="decimal" />
          <Input label="সর্বনিম্ন ভার্সন" value={min} onChange={(e) => setMin(e.target.value)} error={errors.min} placeholder="১.০.০" hint="এর চেয়ে পুরনো অ্যাপ বন্ধ হবে" inputMode="decimal" />
        </div>
        <Switch checked={soft} onChange={setSoft} label="আপডেটের নরম অনুরোধ" hint="চালু থাকলে পুরনো অ্যাপে আপডেটের বার্তা দেখাবে, বন্ধ করবে না" />
      </Section>

      <Section title="মেইনটেন্যান্স">
        <Switch checked={maint} onChange={setMaint} label="মেইনটেন্যান্স মোড" hint="চালু থাকলে কেউ অ্যাপ ব্যবহার করতে পারবে না" />
        <div className="flex flex-col gap-1.5">
          <label htmlFor="ac-msg" className="text-sm font-medium text-ink">
            ইউজারকে বার্তা
          </label>
          <textarea id="ac-msg" rows={3} value={msg} onChange={(e) => setMsg(e.target.value)} placeholder="যেমন: সার্ভারের কাজ চলছে, বিকেল ৫টার মধ্যে অ্যাপ আবার চালু হবে" className={`${inputClass()} h-auto py-2.5`} />
        </div>
        <div className="flex flex-col gap-1.5">
          <span className="text-sm font-medium text-ink">কখন শেষ হবে (ঐচ্ছিক)</span>
          <UntilPicker value={until} onChange={setUntil} />
        </div>
      </Section>

      <Section title="সাপোর্ট ও লিংক">
        <div className="grid gap-4 sm:grid-cols-2">
          <Input label="সাপোর্ট হোয়াটসঅ্যাপ" value={wa} onChange={(e) => setWa(e.target.value)} inputMode="tel" placeholder="+8801712345678" hint="দেশের কোড সহ" />
          <Input label="সাপোর্ট ইমেইল" value={email} onChange={(e) => setEmail(e.target.value)} type="text" inputMode="email" placeholder="support@example.com" />
          <Input label="প্রাইভেসি পলিসি লিংক" value={privacy} onChange={(e) => setPrivacy(e.target.value)} inputMode="url" placeholder="https://example.com/privacy" />
          <Input label="শর্তাবলী লিংক" value={terms} onChange={(e) => setTerms(e.target.value)} inputMode="url" placeholder="https://example.com/terms" />
        </div>
      </Section>

      <div className="flex flex-wrap items-center justify-between gap-3">
        <p className="text-sm text-soft">
          শেষ বদল: {config.updated_by_name ?? '—'}, {fmtDateTime(config.updated_at)}
        </p>
        <Button type="submit" disabled={!changed} loading={save.isPending && !confirming}>
          সেভ করুন
        </Button>
      </div>

      <ConfirmDialog
        open={confirming}
        title="মেইনটেন্যান্স চালু করবেন?"
        body="সব ইউজার অ্যাপ ব্যবহার করতে পারবে না"
        confirmLabel="চালু করুন"
        tone="danger"
        onConfirm={async () => {
          await save.mutateAsync();
        }}
        onClose={() => setConfirming(false)}
      />
    </form>
  );
}
