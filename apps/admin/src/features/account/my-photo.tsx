'use client';

import { useRef, useState } from 'react';
import { useQueryClient } from '@tanstack/react-query';
import { ImageUp, Loader2, Trash2 } from 'lucide-react';
import { Button, Card, ConfirmDialog, useToast } from '@/components/ui';
import { useAdmin } from '@/features/auth/use-admin';
import { Avatar } from '@/features/users/avatar';
import { friendlyError } from '@/lib/errors';
import { checkImageFile, removePhoto, uploadPhoto } from './photo-api';
import { shrinkImage } from './shrink-image';
import { fetchMyProfile, MY_PROFILE_KEY, useMyProfile } from './use-my-profile';

/** The admin's own photo: pick, shrink, upload; or remove after a confirm. */
export function MyPhoto() {
  const { admin } = useAdmin();
  const profile = useMyProfile();
  const qc = useQueryClient();
  const toast = useToast();
  const input = useRef<HTMLInputElement>(null);
  const [busy, setBusy] = useState(false);
  const [confirming, setConfirming] = useState(false);

  if (!admin) return null;
  const uid = admin.user_id;
  const fullName = profile.data?.full_name ?? admin.name;
  const url = profile.data?.avatar_url ?? null;
  const refresh = () => qc.invalidateQueries({ queryKey: MY_PROFILE_KEY(uid) });
  // The name or photo may have changed in the app since this page loaded: write over the latest.
  const latest = async () => {
    const p = await qc.fetchQuery({ queryKey: MY_PROFILE_KEY(uid), queryFn: () => fetchMyProfile(uid), staleTime: 0 });
    return { fullName: p?.full_name ?? admin.name, url: p?.avatar_url ?? null };
  };

  async function picked(f: File | undefined) {
    if (input.current) input.current.value = ''; // the same file can be picked again
    if (!f) return;
    const refusal = checkImageFile(f);
    if (refusal) return toast.error(refusal);
    setBusy(true);
    try {
      const jpeg = await shrinkImage(f);
      const now = await latest();
      await uploadPhoto({ uid, fullName: now.fullName, previousUrl: now.url, jpeg });
      await refresh();
      toast.success('ছবি বদলানো হয়েছে');
    } catch (e) {
      toast.error(friendlyError(e));
    } finally {
      setBusy(false);
    }
  }

  async function remove() {
    const now = await latest();
    await removePhoto({ uid, fullName: now.fullName, currentUrl: now.url });
    await refresh();
    toast.success('ছবি সরানো হয়েছে');
  }

  return (
    <Card title="প্রোফাইল ছবি">
      <div className="flex flex-wrap items-center gap-5">
        <div className="relative">
          <Avatar key={url ?? 'none'} name={fullName} url={url} className="size-24 text-3xl" />
          {busy && (
            <span className="absolute inset-0 grid place-items-center rounded-full bg-ink/40">
              <Loader2 className="size-7 animate-spin text-white" aria-label="আপলোড হচ্ছে" />
            </span>
          )}
        </div>
        <div className="flex flex-col gap-2">
          <div className="flex flex-wrap gap-2">
            <Button variant="secondary" size="sm" icon={ImageUp} disabled={busy} onClick={() => input.current?.click()}>
              ছবি বদলান
            </Button>
            {url && (
              <Button variant="ghost" size="sm" icon={Trash2} disabled={busy} onClick={() => setConfirming(true)}>
                ছবি সরান
              </Button>
            )}
          </div>
          <p className="text-[13px] text-soft">JPG, PNG বা WebP</p>
        </div>
        <input
          ref={input}
          type="file"
          accept="image/*"
          aria-label="ছবি বাছুন"
          tabIndex={-1}
          className="sr-only"
          onChange={(e) => void picked(e.target.files?.[0])}
        />
      </div>
      <ConfirmDialog
        open={confirming}
        title="ছবি সরাবেন?"
        body="ছবি সরালে প্যানেল আর অ্যাপ, দুই জায়গাতেই নামের প্রথম অক্ষর দেখাবে।"
        confirmLabel="ছবি সরান"
        tone="danger"
        onConfirm={remove}
        onClose={() => setConfirming(false)}
      />
    </Card>
  );
}
