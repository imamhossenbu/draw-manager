import { beforeEach, describe, expect, it, vi } from 'vitest';
import { render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { AdminContext } from '@/features/auth/use-admin';
import { ToastViewport } from '@/components/ui';
import { ADMIN, mockSupabase, profileRow, resetMocks } from '../auth/mocks';

vi.mock('@/lib/supabase', async () => ({ supabase: (await import('../auth/mocks')).mockSupabase }));
const api = vi.hoisted(() => ({ uploadPhoto: vi.fn(), removePhoto: vi.fn() }));
vi.mock('@/features/account/photo-api', async () => ({
  ...(await vi.importActual<typeof import('@/features/account/photo-api')>('@/features/account/photo-api')),
  ...api,
}));
const shrunk = new Blob(['small'], { type: 'image/jpeg' });
const shrink = vi.hoisted(() => ({ shrinkImage: vi.fn() }));
vi.mock('@/features/account/shrink-image', () => shrink);

import { MyPhoto } from '@/features/account/my-photo';

const URL1 = 'https://x.supabase.co/storage/v1/object/public/avatars/u1/1.jpg';

function wrap(avatar_url: string | null) {
  profileRow({ full_name: 'রহিম', phone: '+8801712345678', avatar_url });
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  render(
    <QueryClientProvider client={qc}>
      <AdminContext.Provider value={{ admin: ADMIN as never, loading: false }}>
        <MyPhoto />
        <ToastViewport />
      </AdminContext.Provider>
    </QueryClientProvider>,
  );
}

const picker = () => screen.getByLabelText('ছবি বাছুন') as HTMLInputElement;
const png = () => new File(['p'], 'me.png', { type: 'image/png' });

beforeEach(() => {
  resetMocks();
  api.uploadPhoto.mockReset().mockResolvedValue(URL1);
  api.removePhoto.mockReset().mockResolvedValue(undefined);
  shrink.shrinkImage.mockReset().mockResolvedValue(shrunk);
});

describe('MyPhoto', () => {
  it('shows the first letter and only ছবি বদলান when there is no photo', async () => {
    wrap(null);
    expect(await screen.findByTestId('avatar-fallback')).toHaveTextContent('র');
    expect(screen.getByRole('button', { name: 'ছবি বদলান' })).toBeInTheDocument();
    expect(screen.queryByRole('button', { name: 'ছবি সরান' })).not.toBeInTheDocument();
  });

  it('shows the photo and ছবি সরান when there is one', async () => {
    wrap(URL1);
    expect(await screen.findByRole('img', { name: 'রহিম' })).toHaveAttribute('src', URL1);
    expect(screen.getByRole('button', { name: 'ছবি সরান' })).toBeInTheDocument();
  });

  it('picking a file uploads the shrunk jpeg with the full name and toasts', async () => {
    const user = userEvent.setup();
    wrap(null);
    await screen.findByTestId('avatar-fallback');
    await user.upload(picker(), png());
    await waitFor(() =>
      expect(api.uploadPhoto).toHaveBeenCalledWith({ uid: 'u1', fullName: 'রহিম', previousUrl: null, jpeg: shrunk }),
    );
    expect(await screen.findByText('ছবি বদলানো হয়েছে')).toBeInTheDocument();
  });

  it('uses the latest name and photo from the server, not the cached ones', async () => {
    const user = userEvent.setup();
    wrap(null);
    await screen.findByTestId('avatar-fallback');
    // Renamed and given a photo in the app meanwhile.
    profileRow({ full_name: 'করিম', phone: null, avatar_url: URL1 });
    await user.upload(picker(), png());
    await waitFor(() =>
      expect(api.uploadPhoto).toHaveBeenCalledWith({ uid: 'u1', fullName: 'করিম', previousUrl: URL1, jpeg: shrunk }),
    );
  });

  it('a non-image shows the refusal and uploads nothing', async () => {
    const user = userEvent.setup({ applyAccept: false });
    wrap(null);
    await screen.findByTestId('avatar-fallback');
    await user.upload(picker(), new File(['t'], 'a.txt', { type: 'text/plain' }));
    expect(await screen.findByText('ছবির ফাইল বাছুন')).toBeInTheDocument();
    expect(shrink.shrinkImage).not.toHaveBeenCalled();
    expect(api.uploadPhoto).not.toHaveBeenCalled();
  });

  it('the same file picked twice uploads twice', async () => {
    const user = userEvent.setup();
    wrap(null);
    await screen.findByTestId('avatar-fallback');
    const f = png();
    await user.upload(picker(), f);
    await waitFor(() => expect(api.uploadPhoto).toHaveBeenCalledTimes(1));
    await waitFor(() => expect(screen.getByRole('button', { name: 'ছবি বদলান' })).toBeEnabled());
    expect(picker().value).toBe('');
    await user.upload(picker(), f);
    await waitFor(() => expect(api.uploadPhoto).toHaveBeenCalledTimes(2));
  });

  it('while uploading the buttons are disabled', async () => {
    const user = userEvent.setup();
    api.uploadPhoto.mockReturnValue(new Promise(() => {}));
    wrap(URL1);
    await screen.findByRole('img', { name: 'রহিম' });
    await user.upload(picker(), png());
    await waitFor(() => expect(screen.getByRole('button', { name: 'ছবি বদলান' })).toBeDisabled());
    expect(screen.getByRole('button', { name: 'ছবি সরান' })).toBeDisabled();
  });

  it('upload failure shows the friendly Bangla error', async () => {
    const user = userEvent.setup();
    api.uploadPhoto.mockRejectedValue({ hint: 'INVALID_AVATAR', message: 'x' });
    wrap(null);
    await screen.findByTestId('avatar-fallback');
    await user.upload(picker(), png());
    expect(await screen.findByText('ছবি সেভ হয়নি, আবার চেষ্টা করুন')).toBeInTheDocument();
  });

  it('remove asks first, then calls removePhoto and toasts', async () => {
    const user = userEvent.setup();
    wrap(URL1);
    await user.click(await screen.findByRole('button', { name: 'ছবি সরান' }));
    const dlg = await screen.findByRole('alertdialog');
    expect(dlg).toHaveAccessibleName('ছবি সরাবেন?');
    expect(api.removePhoto).not.toHaveBeenCalled();
    await user.click(within(dlg).getByRole('button', { name: 'ছবি সরান' }));
    await waitFor(() => expect(api.removePhoto).toHaveBeenCalledWith({ uid: 'u1', fullName: 'রহিম', currentUrl: URL1 }));
    expect(await screen.findByText('ছবি সরানো হয়েছে')).toBeInTheDocument();
    expect(mockSupabase.from).toHaveBeenCalledWith('profiles');
  });
});
