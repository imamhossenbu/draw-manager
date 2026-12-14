import { beforeEach, describe, expect, it, vi } from 'vitest';

const BASE = 'https://x.supabase.co/storage/v1/object/public/avatars/';
const bucket = vi.hoisted(() => ({ upload: vi.fn(), getPublicUrl: vi.fn(), remove: vi.fn() }));
const sb = vi.hoisted(() => ({ rpc: vi.fn(), storage: { from: vi.fn() } }));
vi.mock('@/lib/supabase', () => ({ supabase: sb }));

import { checkImageFile, ownObjectPath, removePhoto, uploadPhoto } from '@/features/account/photo-api';

const jpeg = new Blob(['x'], { type: 'image/jpeg' });

beforeEach(() => {
  bucket.upload.mockReset().mockResolvedValue({ data: {}, error: null });
  bucket.remove.mockReset().mockResolvedValue({ data: [], error: null });
  bucket.getPublicUrl.mockReset().mockImplementation((p: string) => ({ data: { publicUrl: BASE + p } }));
  sb.storage.from.mockReset().mockReturnValue(bucket);
  sb.rpc.mockReset().mockResolvedValue({ data: null, error: null });
});

describe('uploadPhoto', () => {
  it('uploads <uid>/<ms>.jpg without upsert, saves the url with the full name, then deletes the old object', async () => {
    const url = await uploadPhoto({ uid: 'u1', fullName: 'রহিম', previousUrl: `${BASE}u1/old.jpg`, jpeg });
    expect(sb.storage.from).toHaveBeenCalledWith('avatars');
    const [path, body, opts] = bucket.upload.mock.calls[0];
    expect(path).toMatch(/^u1\/\d+\.jpg$/);
    expect(body).toBe(jpeg);
    expect(opts).toEqual({ contentType: 'image/jpeg', upsert: false });
    expect(url).toBe(BASE + path);
    expect(sb.rpc).toHaveBeenCalledWith('update_my_profile', { p_full_name: 'রহিম', p_avatar_url: url });
    expect(bucket.remove).toHaveBeenCalledWith(['u1/old.jpg']);
  });

  it('a failed old delete still resolves', async () => {
    bucket.remove.mockRejectedValue(new Error('net'));
    await expect(uploadPhoto({ uid: 'u1', fullName: 'রহিম', previousUrl: `${BASE}u1/old.jpg`, jpeg })).resolves.toMatch(BASE);
  });

  it('a failed upload rethrows and never touches the profile', async () => {
    bucket.upload.mockResolvedValue({ data: null, error: { message: 'too big' } });
    await expect(uploadPhoto({ uid: 'u1', fullName: 'রহিম', previousUrl: null, jpeg })).rejects.toMatchObject({ message: 'too big' });
    expect(sb.rpc).not.toHaveBeenCalled();
  });

  it('a failed rpc deletes the new object and rethrows', async () => {
    sb.rpc.mockResolvedValue({ data: null, error: { hint: 'INVALID_AVATAR', message: 'x' } });
    await expect(uploadPhoto({ uid: 'u1', fullName: 'রহিম', previousUrl: `${BASE}u1/old.jpg`, jpeg })).rejects.toMatchObject({ hint: 'INVALID_AVATAR' });
    const newPath = bucket.upload.mock.calls[0][0];
    expect(bucket.remove).toHaveBeenCalledTimes(1);
    expect(bucket.remove).toHaveBeenCalledWith([newPath]);
  });
});

describe('removePhoto', () => {
  it('sends null then deletes the current object', async () => {
    await removePhoto({ uid: 'u1', fullName: 'রহিম', currentUrl: `${BASE}u1/a.jpg` });
    expect(sb.rpc).toHaveBeenCalledWith('update_my_profile', { p_full_name: 'রহিম', p_avatar_url: null });
    expect(bucket.remove).toHaveBeenCalledWith(['u1/a.jpg']);
  });

  it('a failed rpc rethrows and deletes nothing', async () => {
    sb.rpc.mockResolvedValue({ data: null, error: { message: 'x' } });
    await expect(removePhoto({ uid: 'u1', fullName: 'রহিম', currentUrl: `${BASE}u1/a.jpg` })).rejects.toBeTruthy();
    expect(bucket.remove).not.toHaveBeenCalled();
  });
});

describe('ownObjectPath', () => {
  it('ignores other users, other hosts and ..', () => {
    expect(ownObjectPath(`${BASE}u2/a.jpg`, 'u1')).toBeNull();
    expect(ownObjectPath('https://evil.com/x.jpg', 'u1')).toBeNull();
    expect(ownObjectPath(`${BASE}u1/../u2/a.jpg`, 'u1')).toBeNull();
    expect(ownObjectPath(null, 'u1')).toBeNull();
    expect(ownObjectPath(`${BASE}u1/a.jpg?t=1`, 'u1')).toBe('u1/a.jpg');
  });
});

describe('checkImageFile', () => {
  const file = (type: string, size = 10) => new File([new Uint8Array(size)], 'f', { type });
  it('refuses non-images and files over 15 MB', () => {
    expect(checkImageFile(file('text/plain'))).toBe('ছবির ফাইল বাছুন');
    expect(checkImageFile(file('image/png', 16 * 1024 * 1024))).toBe('ছবি ১৫ MB-এর চেয়ে ছোট হতে হবে');
    expect(checkImageFile(file('image/heic'))).toBeNull();
  });
});
