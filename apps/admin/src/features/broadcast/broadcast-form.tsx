'use client';

import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { Send } from 'lucide-react';
import { useEffect, useState } from 'react';
import { Button, Card, ConfirmDialog, inputClass, Select, useToast } from '@/components/ui';
import { friendlyError } from '@/lib/errors';
import { bnDigits } from '@/lib/format';
import { audience, BODY_MAX, sendBroadcast, TARGET_LABEL, TITLE_MAX, type CommitteeOption, type Target } from './api';
import { HISTORY_KEY } from './broadcast-history';
import { CommitteePicker } from './committee-picker';
import { PhonePreview } from './phone-preview';

const TARGETS = (Object.keys(TARGET_LABEL) as Target[]).map((value) => ({ value, label: TARGET_LABEL[value] }));

function useDebounced<T>(value: T, ms = 300): T {
  const [v, setV] = useState(value);
  useEffect(() => {
    const t = setTimeout(() => setV(value), ms);
    return () => clearTimeout(t);
  }, [value, ms]);
  return v;
}

function Counter({ n, max }: { n: number; max: number }) {
  return <span className={n > max ? 'text-bad' : 'text-soft'}>{`${bnDigits(n)}/${bnDigits(max)}`}</span>;
}

export function BroadcastForm() {
  const qc = useQueryClient();
  const toast = useToast();
  const [title, setTitle] = useState('');
  const [body, setBody] = useState('');
  const [target, setTarget] = useState<Target>('all');
  const [chosen, setChosen] = useState<CommitteeOption[]>([]);
  const [confirming, setConfirming] = useState(false);

  const ids = chosen.map((c) => c.id);
  const key = useDebounced(`${target}|${ids.join(',')}`);
  const noPick = target === 'committees' && ids.length === 0;
  const settled = key === `${target}|${ids.join(',')}`;
  const aud = useQuery({
    queryKey: ['broadcast', 'audience', key],
    queryFn: () => audience(target, ids),
    enabled: !noPick && settled,
  });
  const count = !noPick && settled ? aud.data : undefined;

  const send = useMutation({
    mutationFn: () => sendBroadcast({ title: title.trim(), body: body.trim(), target, committeeIds: ids }),
    onSuccess: (r) => {
      setTitle('');
      setBody('');
      setChosen([]);
      setTarget('all');
      void qc.invalidateQueries({ queryKey: HISTORY_KEY });
      toast.success(`${bnDigits(r.sent_count)} জনকে পাঠানো হয়েছে`);
    },
  });

  const filled = title.trim() !== '' && body.trim() !== '' && title.length <= TITLE_MAX && body.length <= BODY_MAX;
  const canSend = filled && count !== undefined && count > 0;

  let audienceText: string | null = null;
  if (noPick) audienceText = 'কোনো কমিটি বাছা হয়নি';
  else if (count === 0) audienceText = 'কেউ পাবেন না';
  else if (count !== undefined) audienceText = `${bnDigits(count)} জন পাবেন`;
  else if (aud.isError) audienceText = friendlyError(aud.error);

  return (
    <div className="grid gap-5 lg:grid-cols-[1fr_300px]">
      <Card title="নতুন Notification">
        <form
          className="flex flex-col gap-4"
          onSubmit={(e) => {
            e.preventDefault();
            if (canSend) setConfirming(true);
          }}
        >
          <Select label="কাদের পাঠাবেন" value={target} onChange={(v) => setTarget(v as Target)} options={TARGETS} />
          {target === 'committees' && <CommitteePicker chosen={chosen} onChange={setChosen} />}
          <div className="flex flex-col gap-1.5">
            <div className="flex items-baseline justify-between">
              <label htmlFor="bc-title" className="text-sm font-medium text-ink">
                শিরোনাম
              </label>
              <span className="text-[13px]"><Counter n={title.length} max={TITLE_MAX} /></span>
            </div>
            <input id="bc-title" placeholder="যেমন: নতুন আপডেট এসেছে" value={title} onChange={(e) => setTitle(e.target.value)} className={inputClass(title.length > TITLE_MAX)} />
          </div>
          <div className="flex flex-col gap-1.5">
            <div className="flex items-baseline justify-between">
              <label htmlFor="bc-body" className="text-sm font-medium text-ink">
                বার্তা
              </label>
              <span className="text-[13px]"><Counter n={body.length} max={BODY_MAX} /></span>
            </div>
            <textarea
              id="bc-body"
              rows={5}
              placeholder="সবাইকে যা জানাতে চান, বিস্তারিত লিখুন"
              value={body}
              onChange={(e) => setBody(e.target.value)}
              className={`${inputClass(body.length > BODY_MAX)} h-auto min-h-28 py-2.5`}
            />
          </div>
          <div className="flex flex-wrap items-center justify-between gap-3">
            <p aria-live="polite" className={`text-sm font-medium ${count === 0 || aud.isError ? 'text-bad' : 'text-teal-dark'}`}>
              {audienceText}
            </p>
            <Button type="submit" icon={Send} disabled={!canSend}>
              পাঠান
            </Button>
          </div>
        </form>
      </Card>
      <div>
        <p className="mb-2 text-sm font-medium text-ink">ফোনে যেমন দেখাবে</p>
        <PhonePreview title={title.trim()} body={body.trim()} />
      </div>
      <ConfirmDialog
        open={confirming}
        title={`এখনই ${bnDigits(count ?? 0)} জনকে পাঠাবেন?`}
        body="পাঠানোর পর ফেরানো যাবে না। প্রাপকের ফোনে push ও অ্যাপের তালিকায় যাবে।"
        confirmLabel="পাঠান"
        tone="default"
        onConfirm={async () => {
          await send.mutateAsync();
        }}
        onClose={() => setConfirming(false)}
      />
    </div>
  );
}
