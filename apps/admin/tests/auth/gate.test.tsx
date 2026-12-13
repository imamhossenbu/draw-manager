import { beforeEach, describe, expect, it, vi } from 'vitest';
import { act, render, screen, waitFor } from '@testing-library/react';
import { useQuery } from '@tanstack/react-query';
import { ADMIN, mockSupabase, nav, profileRow, resetMocks } from './mocks';

vi.mock('@/lib/supabase', async () => ({ supabase: (await import('./mocks')).mockSupabase }));
vi.mock('next/navigation', async () => {
  const { nav } = await import('./mocks');
  return { useRouter: () => nav, usePathname: () => nav.pathname, useSearchParams: () => nav.search };
});

import Providers from '@/app/providers';
import { AdminGate } from '@/features/auth/admin-gate';
import { AppShell } from '@/components/layout/app-shell';
import { clearRedirectGuard } from '@/features/auth/redirect';

const session = { user: { id: 'u1' } };

function BadQuery({ err }: { err: unknown }) {
  useQuery({ queryKey: ['bad'], queryFn: async () => { throw err; } });
  return <p>বিস্তারিত পেজ</p>;
}

function mountShell(child: React.ReactNode, admin = ADMIN) {
  mockSupabase.auth.getSession.mockResolvedValue({ data: { session } });
  mockSupabase.rpc.mockResolvedValue({ data: admin, error: null });
  profileRow({ must_change_password: false, full_name: admin.name, phone: '+8801712345678' });
  render(<Providers><AdminGate><AppShell>{child}</AppShell></AdminGate></Providers>);
}

describe('AdminGate', () => {
  beforeEach(() => { resetMocks(); clearRedirectGuard(); });

  it('sends a signed-out visitor to login with next', async () => {
    nav.pathname = '/users/';
    mockSupabase.auth.getSession.mockResolvedValue({ data: { session: null } });
    render(<Providers><AdminGate><p>secret</p></AdminGate></Providers>);
    await waitFor(() => expect(nav.replace).toHaveBeenCalledWith('/login?next=%2Fusers%2F'));
    expect(screen.queryByText('secret')).toBeNull();
  });

  it('a query failing with USER_BLOCKED signs out and returns to login with next', async () => {
    nav.pathname = '/users/';
    mountShell(<BadQuery err={{ hint: 'USER_BLOCKED', message: 'blocked' }} />);
    await waitFor(() => expect(nav.replace).toHaveBeenCalledWith('/login?next=%2Fusers%2F'));
    expect(mockSupabase.auth.signOut).toHaveBeenCalledWith({ scope: 'local' });
  });

  it('a NOT_AUTH error (session ended elsewhere) also returns to login', async () => {
    nav.pathname = '/committees/';
    mountShell(<BadQuery err={{ hint: 'NOT_AUTH', message: 'x' }} />);
    await waitFor(() => expect(nav.replace).toHaveBeenCalledWith('/login?next=%2Fcommittees%2F'));
  });

  it('other errors do not log the admin out', async () => {
    mountShell(<BadQuery err={{ hint: 'NOT_FOUND', message: 'x' }} />);
    expect(await screen.findByText('বিস্তারিত পেজ')).toBeInTheDocument();
    await act(async () => { await new Promise((r) => setTimeout(r, 50)); });
    expect(nav.replace).not.toHaveBeenCalled();
  });

  it('forces the password-change step while must_change_password is set', async () => {
    mockSupabase.auth.getSession.mockResolvedValue({ data: { session } });
    mockSupabase.rpc.mockResolvedValue({ data: ADMIN, error: null });
    profileRow({ must_change_password: true, full_name: 'রহিম', phone: '+8801712345678' });
    render(<Providers><AdminGate><p>secret</p></AdminGate></Providers>);
    expect(await screen.findByText('নতুন পাসওয়ার্ড বসান')).toBeInTheDocument();
    expect(screen.queryByText('secret')).toBeNull();
  });
});

describe('sidebar permissions', () => {
  beforeEach(() => { resetMocks(); clearRedirectGuard(); });

  it('hides items the admin has no permission for', async () => {
    mountShell(<p>x</p>);
    const nav1 = await screen.findAllByRole('navigation');
    expect(nav1.length).toBeGreaterThan(0);
    expect(screen.getAllByText('কমিটি').length).toBeGreaterThan(0);
    expect(screen.getAllByText('ড্যাশবোর্ড').length).toBeGreaterThan(0);
    expect(screen.queryByText('ইউজার')).toBeNull();
    expect(screen.queryByText('টিম')).toBeNull();
  });

  it('shows the matching item once the permission exists', async () => {
    mountShell(<p>x</p>, { ...ADMIN, permissions: ['users.view', 'admins.manage'] } as typeof ADMIN);
    expect((await screen.findAllByText('ইউজার')).length).toBeGreaterThan(0);
    expect(screen.getAllByText('টিম').length).toBeGreaterThan(0);
    expect(screen.queryByText('অডিট লগ')).toBeNull();
  });
});
