import { supabase } from '@/lib/supabase';

const BUCKET = 'avatars';
const MAX_BYTES = 15 * 1024 * 1024;

const bucket = () => supabase.storage.from(BUCKET);
const publicUrl = (path: string) => bucket().getPublicUrl(path).data.publicUrl;

/** The object path inside our bucket for [url], or null when it is not one of [uid]'s own objects. */
export function ownObjectPath(url: string | null, uid: string): string | null {
  if (!url) return null;
  const prefix = publicUrl('');
  if (!url.startsWith(prefix)) return null;
  let path: string;
  try {
    path = decodeURIComponent(url.slice(prefix.length).split(/[?#]/)[0]);
  } catch {
    return null;
  }
  return path.startsWith(`${uid}/`) && !path.includes('..') ? path : null;
}

/** Best effort: a stray file is harmless, so a failed delete never fails the action. */
async function deleteQuietly(url: string | null, uid: string) {
  const path = ownObjectPath(url, uid);
  if (!path) return;
  try {
    await bucket().remove([path]);
  } catch {
    /* ignore */
  }
}

async function saveProfile(fullName: string, avatarUrl: string | null) {
  const { error } = await supabase.rpc('update_my_profile', { p_full_name: fullName, p_avatar_url: avatarUrl });
  if (error) throw error;
}

/** Same flow as the app: upload a new object, point the profile at it, then remove the old one. */
export async function uploadPhoto(input: { uid: string; fullName: string; previousUrl: string | null; jpeg: Blob }): Promise<string> {
  const path = `${input.uid}/${Date.now()}.jpg`;
  const { error } = await bucket().upload(path, input.jpeg, { contentType: 'image/jpeg', upsert: false });
  if (error) throw error;
  const url = publicUrl(path);
  try {
    await saveProfile(input.fullName, url);
  } catch (e) {
    await deleteQuietly(url, input.uid); // the profile still points at the old photo
    throw e;
  }
  if (input.previousUrl !== url) await deleteQuietly(input.previousUrl, input.uid);
  return url;
}

/** Clears the photo, then removes the old object. */
export async function removePhoto(input: { uid: string; fullName: string; currentUrl: string | null }): Promise<void> {
  await saveProfile(input.fullName, null);
  await deleteQuietly(input.currentUrl, input.uid);
}

/** A Bangla refusal for a file we will not try, or null when it is fine. */
export function checkImageFile(f: File): string | null {
  if (!f.type.startsWith('image/')) return 'ছবির ফাইল বাছুন';
  if (f.size > MAX_BYTES) return 'ছবি ১৫ MB-এর চেয়ে ছোট হতে হবে';
  return null;
}
