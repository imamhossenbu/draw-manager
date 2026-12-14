import { beforeEach, describe, expect, it, vi } from 'vitest';
import { render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { ADMIN, mockSupabase, nav, profileRow, resetMocks } from './mocks';

vi.mock('@/lib/supabase', async () => ({ supabase: (await import('./mocks')).mockSupabase }));
vi.mock('next/navigation', async () => {
  const { nav } = await import('./mocks');
  return { useRouter: () => nav, usePathname: () => nav.pathname, useSearchParams: () => nav.search };
});

import { LoginForm } from '@/features/auth/login-form';

function setup() {
  const qc = new QueryClient();
  render(<QueryClientProvider client={qc}><LoginForm /></QueryClientProvider>);
}
async function fill(phone: string, pw = 'secret1') {
  await userEvent.type(screen.getByLabelText('মোবাইল নম্বর'), phone);
  await userEvent.type(screen.getByLabelText('পাসওয়ার্ড'), pw);
  await userEvent.click(screen.getByRole('button', { name: 'লগইন' }));
}

describe('LoginForm', () => {
  beforeEach(resetMocks);

  it('phone and password fields show placeholders', () => {
    setup();
    expect(screen.getByLabelText('মোবাইল নম্বর')).toHaveAttribute('placeholder');
    expect(screen.getByLabelText('পাসওয়ার্ড')).toHaveAttribute('placeholder');
  });

  it('rejects a malformed phone without any network call', async () => {
    setup();
    await fill('12345');
    expect(await screen.findByText('সঠিক মোবাইল নম্বর দিন')).toBeInTheDocument();
    expect(mockSupabase.auth.signInWithPassword).not.toHaveBeenCalled();
  });

  it('normalizes any phone format into the hidden email', async () => {
    mockSupabase.auth.signInWithPassword.mockResolvedValue({ data: {}, error: { message: 'Invalid login credentials', status: 400 } });
    setup();
    await fill('০১৭১২-৩৪৫৬৭৮');
    await waitFor(() =>
      expect(mockSupabase.auth.signInWithPassword).toHaveBeenCalledWith({
        email: '8801712345678@phone.drawmanager.app',
        password: 'secret1',
      }),
    );
  });

  it('shows a Bangla message, never the raw English one, on a wrong password', async () => {
    mockSupabase.auth.signInWithPassword.mockResolvedValue({ data: {}, error: { message: 'Invalid login credentials', status: 400 } });
    setup();
    await fill('01712345678');
    expect(await screen.findByText('ফোন নম্বর বা পাসওয়ার্ড ভুল')).toBeInTheDocument();
    expect(screen.queryByText(/Invalid/)).toBeNull();
  });

  it('signs out and explains when the account is not an admin', async () => {
    mockSupabase.auth.signInWithPassword.mockResolvedValue({ data: {}, error: null });
    mockSupabase.rpc.mockResolvedValue({ data: null, error: null });
    setup();
    await fill('01712345678');
    expect(await screen.findByText('এই অ্যাকাউন্ট অ্যাডমিন নয়')).toBeInTheDocument();
    expect(mockSupabase.auth.signOut).toHaveBeenCalled();
    expect(nav.replace).not.toHaveBeenCalled();
  });

  it('forces a password change when must_change_password is set, then continues to next', async () => {
    nav.search = new URLSearchParams('next=/users/');
    mockSupabase.auth.signInWithPassword.mockResolvedValue({ data: { user: { id: 'u1' } }, error: null });
    mockSupabase.rpc.mockImplementation(async (fn: string) => ({ data: fn === 'admin_me' ? ADMIN : null, error: null }));
    mockSupabase.auth.updateUser.mockResolvedValue({ error: null });
    profileRow({ must_change_password: true, full_name: 'রহিম', phone: '+8801712345678' });
    setup();
    await fill('01712345678');
    expect(await screen.findByText('নতুন পাসওয়ার্ড বসান')).toBeInTheDocument();
    expect(screen.getByLabelText('নতুন পাসওয়ার্ড')).toHaveAttribute('placeholder');
    expect(screen.getByLabelText('আবার লিখুন')).toHaveAttribute('placeholder');
    expect(nav.replace).not.toHaveBeenCalled();
    await userEvent.type(screen.getByLabelText('নতুন পাসওয়ার্ড'), 'newpass1');
    await userEvent.type(screen.getByLabelText('আবার লিখুন'), 'newpass1');
    await userEvent.click(screen.getByRole('button', { name: 'পাসওয়ার্ড বদলান' }));
    await waitFor(() => expect(nav.replace).toHaveBeenCalledWith('/users/'));
    expect(mockSupabase.auth.updateUser).toHaveBeenCalledWith({ password: 'newpass1' });
    expect(mockSupabase.rpc).toHaveBeenCalledWith('mark_password_changed');
  });

  it('ignores a hostile next and goes home', async () => {
    nav.search = new URLSearchParams('next=//evil.com');
    mockSupabase.auth.signInWithPassword.mockResolvedValue({ data: { user: { id: 'u1' } }, error: null });
    mockSupabase.rpc.mockResolvedValue({ data: ADMIN, error: null });
    profileRow({ must_change_password: false, full_name: 'রহিম', phone: '+8801712345678' });
    setup();
    await fill('01712345678');
    await waitFor(() => expect(nav.replace).toHaveBeenCalledWith('/'));
  });
});
