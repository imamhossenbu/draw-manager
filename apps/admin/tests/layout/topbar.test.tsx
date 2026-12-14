import { beforeEach, describe, expect, it, vi } from 'vitest';
import { render, screen } from '@testing-library/react';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { AdminContext } from '@/features/auth/use-admin';
import { ADMIN, profileRow, resetMocks } from '../auth/mocks';

vi.mock('@/lib/supabase', async () => ({ supabase: (await import('../auth/mocks')).mockSupabase }));
vi.mock('next/navigation', async () => {
  const { nav } = await import('../auth/mocks');
  return { useRouter: () => nav, usePathname: () => nav.pathname, useSearchParams: () => nav.search };
});

import { Topbar } from '@/components/layout/topbar';

const URL1 = 'https://x.supabase.co/storage/v1/object/public/avatars/u1/1.jpg';

function wrap(avatar_url: string | null) {
  profileRow({ full_name: 'রহিম', phone: null, avatar_url });
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  render(
    <QueryClientProvider client={qc}>
      <AdminContext.Provider value={{ admin: ADMIN as never, loading: false }}>
        <Topbar title="ড্যাশবোর্ড" onMenu={() => {}} />
      </AdminContext.Provider>
    </QueryClientProvider>,
  );
}

beforeEach(() => resetMocks());

describe('Topbar', () => {
  it('shows the photo when the profile has one', async () => {
    wrap(URL1);
    expect(await screen.findByRole('img', { name: 'রহিম' })).toHaveAttribute('src', URL1);
  });

  it('falls back to the first letter', async () => {
    wrap(null);
    expect(await screen.findByTestId('avatar-fallback')).toHaveTextContent('র');
  });
});
