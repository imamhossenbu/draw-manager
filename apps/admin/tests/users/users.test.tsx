import { beforeEach, describe, expect, it, vi } from 'vitest';
import { fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { AdminContext } from '@/features/auth/use-admin';
import { nav } from '../auth/mocks';

const api = vi.hoisted(() => ({
  PAGE_SIZE: 25,
  listUsers: vi.fn(),
  getUser: vi.fn(),
  setUserBlocked: vi.fn(),
  logoutEverywhere: vi.fn(),
  resetPassword: vi.fn(),
}));
vi.mock('@/features/users/api', () => api);
vi.mock('next/navigation', async () => {
  const { nav } = await import('../auth/mocks');
  return { useRouter: () => nav, usePathname: () => '/users', useSearchParams: () => nav.search };
});

import { UserDetailView } from '@/features/users/user-detail';
import { UserList } from '@/features/users/user-list';

function wrap(ui: React.ReactElement, perms: string[], over: { is_super?: boolean; user_id?: string } = {}) {
  const admin = { user_id: 'me', name: 'ক', role: 'r', is_super: false, permissions: perms as never, ...over };
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  return render(
    <QueryClientProvider client={qc}>
      <AdminContext.Provider value={{ admin, loading: false }}>{ui}</AdminContext.Provider>
    </QueryClientProvider>,
  );
}

const row = (over = {}) => ({
  id: 'u1', full_name: 'রহিম', phone: '+8801812990011', email: 'r@x.com', email_verified: true, avatar_url: null,
  is_blocked: false, is_admin: false, committees: 3, managing: 2, deletion_requested: false, created_at: '2026-11-01T00:00:00Z', ...over,
});
const detail = (over = {}) => ({
  profile: { id: 'u1', full_name: 'রহিম', phone: '+8801812990011', email: 'r@x.com', email_verified: true, avatar_url: null, is_blocked: false, must_change_password: false, created_at: '2026-11-01T00:00:00Z' },
  admin: null,
  committees: [{ committee_id: 'c1', name: 'বন্ধু সমিতি', status: 'running', role: 'manager', member_status: 'approved', shares: 2 }],
  managed_active: [{ id: 'c1', name: 'বন্ধু সমিতি' }, { id: 'c2', name: 'পাড়া সমিতি' }],
  last_seen: null, app_version: null, deletion: null, ...over,
});

beforeEach(() => {
  Object.values(api).forEach((v) => typeof v === 'function' && 'mockReset' in v && v.mockReset());
  nav.search = new URLSearchParams();
  nav.replace.mockReset();
});

describe('user list', () => {
  it('shows every column and the badges', async () => {
    api.listUsers.mockResolvedValue({ rows: [row({ is_blocked: true, is_admin: true, deletion_requested: true })], total: 1 });
    wrap(<UserList />, ['users.view']);
    expect((await screen.findAllByText('রহিম')).length).toBeGreaterThan(0);
    for (const h of ['নাম', 'ফোন', 'ইমেইল', 'কমিটি', 'ম্যানেজার', 'অবস্থা', 'যোগ দিয়েছেন']) {
      expect(screen.getByRole('columnheader', { name: h })).toBeInTheDocument();
    }
    expect(screen.getAllByText('ব্লক').length).toBeGreaterThan(0);
    expect(screen.getAllByText('অ্যাডমিন').length).toBeGreaterThan(0);
    expect(screen.getAllByText('মোছার অনুরোধ').length).toBeGreaterThan(0);
  });

  it('passes URL filters and page to the query; invalid page falls back to 1', async () => {
    api.listUsers.mockResolvedValue({ rows: [], total: 0 });
    nav.search = new URLSearchParams('q=রহিম&blocked=true&managers=false&deleting=true&page=3');
    const r = wrap(<UserList />, ['users.view']);
    await waitFor(() =>
      expect(api.listUsers).toHaveBeenCalledWith({ q: 'রহিম', blocked: 'true', managers: 'false', deleting: 'true', page: 3 }),
    );
    r.unmount();
    api.listUsers.mockClear();
    nav.search = new URLSearchParams('page=abc');
    wrap(<UserList />, ['users.view']);
    await waitFor(() => expect(api.listUsers).toHaveBeenCalledWith({ q: '', blocked: '', managers: '', deleting: '', page: 1 }));
  });

  it('changing a filter drops the page', async () => {
    api.listUsers.mockResolvedValue({ rows: [], total: 0 });
    nav.search = new URLSearchParams('blocked=true&page=3');
    wrap(<UserList />, ['users.view']);
    await userEvent.click(await screen.findByRole('combobox', { name: 'ম্যানেজার' }));
    await userEvent.click(await screen.findByRole('option', { name: 'হ্যাঁ' }));
    expect(nav.replace).toHaveBeenCalledWith('/users?blocked=true&managers=true');
  });

  it('shows the empty state', async () => {
    api.listUsers.mockResolvedValue({ rows: [], total: 0 });
    wrap(<UserList />, ['users.view']);
    expect(await screen.findByText('এখনো কোনো ইউজার নেই')).toBeInTheDocument();
  });
});

describe('avatar', () => {
  it('list shows the image, or the initial when null', async () => {
    api.listUsers.mockResolvedValue({
      rows: [row({ id: 'a', full_name: 'রহিম', avatar_url: 'https://x/a.png' }), row({ id: 'b', full_name: 'করিম', avatar_url: null })],
      total: 2,
    });
    wrap(<UserList />, ['users.view']);
    const imgs = await screen.findAllByRole('img', { name: 'রহিম' });
    expect(imgs[0]).toHaveAttribute('src', 'https://x/a.png');
    expect(imgs[0]).toHaveAttribute('loading', 'lazy');
    expect(screen.getAllByTestId('avatar-fallback')[0]).toHaveTextContent('ক');
  });

  it('detail falls back to the initial on image load error', async () => {
    nav.search = new URLSearchParams('id=u1');
    api.getUser.mockResolvedValue(detail({ profile: { ...detail().profile, avatar_url: 'https://x/bad.png' } }));
    wrap(<UserDetailView />, ['users.view']);
    const img = await screen.findByRole('img', { name: 'রহিম' });
    fireEvent.error(img);
    expect(await screen.findByTestId('avatar-fallback')).toHaveTextContent('র');
  });
});

describe('user detail', () => {
  beforeEach(() => {
    nav.search = new URLSearchParams('id=u1');
  });

  it('shows not-found without id and on NOT_FOUND', async () => {
    nav.search = new URLSearchParams();
    const r = wrap(<UserDetailView />, ['users.view']);
    expect(await screen.findByText('ইউজার পাওয়া যায়নি')).toBeInTheDocument();
    r.unmount();
    nav.search = new URLSearchParams('id=zzz');
    api.getUser.mockRejectedValue({ hint: 'NOT_FOUND', message: 'x' });
    wrap(<UserDetailView />, ['users.view']);
    expect(await screen.findByText('ইউজার পাওয়া যায়নি')).toBeInTheDocument();
  });

  it('hides danger buttons without the permissions', async () => {
    api.getUser.mockResolvedValue(detail());
    wrap(<UserDetailView />, ['users.view']);
    await screen.findByText('বন্ধু সমিতি', { selector: 'a' });
    expect(screen.queryByRole('button', { name: 'অস্থায়ী পাসওয়ার্ড দিন' })).toBeNull();
    expect(screen.queryByRole('button', { name: 'সব device থেকে লগআউট' })).toBeNull();
    expect(screen.queryByRole('button', { name: 'Block করুন' })).toBeNull();
  });

  it('temp password: one dialog, two steps; closing clears the password', async () => {
    api.getUser.mockResolvedValue(detail());
    api.resetPassword.mockResolvedValue('Abc-1234-xyz');
    wrap(<UserDetailView />, ['users.view', 'users.reset_password']);
    await userEvent.click(await screen.findByRole('button', { name: 'অস্থায়ী পাসওয়ার্ড দিন' }));
    const dlg = await screen.findByRole('dialog');
    expect(within(dlg).getByText(/রহিম-এর নিজের নম্বর থেকে যোগাযোগ আর কমিটি মিলিয়েছেন তো/)).toBeInTheDocument();
    await userEvent.click(within(dlg).getByRole('button', { name: 'অস্থায়ী পাসওয়ার্ড বানান' }));
    expect(await within(dlg).findByText('Abc-1234-xyz')).toBeInTheDocument();
    expect(within(dlg).getByText('এটা আর দেখা যাবে না — এখনই ইউজারকে দিন')).toBeInTheDocument();
    expect(api.resetPassword).toHaveBeenCalledWith('u1');
    expect(screen.queryByRole('alertdialog')).toBeNull();

    await userEvent.click(within(dlg).getByRole('button', { name: 'বন্ধ করুন' }));
    await waitFor(() => expect(screen.queryByText('Abc-1234-xyz')).toBeNull());
    await userEvent.click(screen.getByRole('button', { name: 'অস্থায়ী পাসওয়ার্ড দিন' }));
    const again = await screen.findByRole('dialog');
    expect(screen.queryByText('Abc-1234-xyz')).toBeNull();
    expect(within(again).getByRole('button', { name: 'অস্থায়ী পাসওয়ার্ড বানান' })).toBeInTheDocument();
  });

  it('temp password: copy uses the clipboard; failure keeps the password visible', async () => {
    api.getUser.mockResolvedValue(detail());
    api.resetPassword.mockResolvedValue('Abc-1234-xyz');
    const writeText = vi.fn().mockResolvedValue(undefined);
    Object.defineProperty(navigator, 'clipboard', { value: { writeText }, configurable: true });
    wrap(<UserDetailView />, ['users.view', 'users.reset_password']);
    await userEvent.click(await screen.findByRole('button', { name: 'অস্থায়ী পাসওয়ার্ড দিন' }));
    const dlg = await screen.findByRole('dialog');
    await userEvent.click(within(dlg).getByRole('button', { name: 'অস্থায়ী পাসওয়ার্ড বানান' }));
    await within(dlg).findByText('Abc-1234-xyz');
    writeText.mockRejectedValueOnce(new Error('denied'));
    fireEvent.click(within(dlg).getByRole('button', { name: 'কপি করুন' }));
    await waitFor(() => expect(writeText).toHaveBeenCalledWith('Abc-1234-xyz'));
    expect(within(dlg).getByText('Abc-1234-xyz')).toBeInTheDocument();
  });

  it('temp password: a failure shows the friendly error and stays on step one', async () => {
    api.getUser.mockResolvedValue(detail());
    api.resetPassword.mockRejectedValue({ hint: 'ADMIN_TARGET', message: 'x' });
    wrap(<UserDetailView />, ['users.view', 'users.reset_password']);
    await userEvent.click(await screen.findByRole('button', { name: 'অস্থায়ী পাসওয়ার্ড দিন' }));
    const dlg = await screen.findByRole('dialog');
    await userEvent.click(within(dlg).getByRole('button', { name: 'অস্থায়ী পাসওয়ার্ড বানান' }));
    expect(await within(dlg).findByRole('alert')).toHaveTextContent('অ্যাডমিনের ওপর এই কাজ করা যায় না');
    expect(within(dlg).getByRole('button', { name: 'অস্থায়ী পাসওয়ার্ড বানান' })).toBeInTheDocument();
  });

  it('block: typing the phone in any format enables the button; managed committees are linked', async () => {
    api.getUser.mockResolvedValue(detail());
    api.setUserBlocked.mockResolvedValue(undefined);
    wrap(<UserDetailView />, ['users.view', 'users.block']);
    await userEvent.click(await screen.findByRole('button', { name: 'Block করুন' }));
    const dlg = await screen.findByRole('alertdialog');
    expect(within(dlg).getByText('০১৮১২৯৯০০১১')).toBeInTheDocument();
    const links = within(dlg).getAllByRole('link');
    expect(links).toHaveLength(2);
    expect(links[0]).toHaveAttribute('href', '/committees/view?id=c1');
    expect(links[1]).toHaveAttribute('href', '/committees/view?id=c2');
    const btn = within(dlg).getByRole('button', { name: 'Block করুন' });
    expect(btn).toBeDisabled();
    await userEvent.type(within(dlg).getByRole('textbox'), '+8801812990011');
    expect(btn).toBeEnabled();
    await userEvent.click(btn);
    await waitFor(() => expect(api.setUserBlocked).toHaveBeenCalledWith('u1', true));
  });

  it('block: a wrong number keeps the button disabled; no warning without managed committees', async () => {
    api.getUser.mockResolvedValue(detail({ managed_active: [] }));
    wrap(<UserDetailView />, ['users.view', 'users.block']);
    await userEvent.click(await screen.findByRole('button', { name: 'Block করুন' }));
    const dlg = await screen.findByRole('alertdialog');
    expect(within(dlg).queryAllByRole('link')).toHaveLength(0);
    await userEvent.type(within(dlg).getByRole('textbox'), '01812990012');
    expect(within(dlg).getByRole('button', { name: 'Block করুন' })).toBeDisabled();
  });

  it('unblock needs no dialog', async () => {
    api.getUser.mockResolvedValue(detail({ profile: { ...detail().profile, is_blocked: true } }));
    api.setUserBlocked.mockResolvedValue(undefined);
    wrap(<UserDetailView />, ['users.view', 'users.block']);
    await userEvent.click(await screen.findByRole('button', { name: 'Unblock করুন' }));
    await waitFor(() => expect(api.setUserBlocked).toHaveBeenCalledWith('u1', false));
    expect(screen.queryByRole('alertdialog')).toBeNull();
  });

  it('after logout everywhere the detail is refetched', async () => {
    api.getUser.mockResolvedValue(detail());
    api.logoutEverywhere.mockResolvedValue(undefined);
    wrap(<UserDetailView />, ['users.view', 'users.reset_password']);
    await userEvent.click(await screen.findByRole('button', { name: 'সব device থেকে লগআউট' }));
    const dlg = await screen.findByRole('alertdialog');
    expect(api.getUser).toHaveBeenCalledTimes(1);
    await userEvent.click(within(dlg).getByRole('button', { name: 'লগআউট করান' }));
    await waitFor(() => expect(api.getUser).toHaveBeenCalledTimes(2));
  });

  it('after reset the detail refetches only when the dialog closes', async () => {
    api.getUser.mockResolvedValue(detail());
    api.resetPassword.mockResolvedValue('Abc-1234-xyz');
    wrap(<UserDetailView />, ['users.view', 'users.reset_password']);
    await userEvent.click(await screen.findByRole('button', { name: 'অস্থায়ী পাসওয়ার্ড দিন' }));
    const dlg = await screen.findByRole('dialog');
    await userEvent.click(within(dlg).getByRole('button', { name: 'অস্থায়ী পাসওয়ার্ড বানান' }));
    await within(dlg).findByText('Abc-1234-xyz');
    expect(api.getUser).toHaveBeenCalledTimes(1);
    await userEvent.click(within(dlg).getByRole('button', { name: 'দেওয়া হয়েছে' }));
    await waitFor(() => expect(api.getUser).toHaveBeenCalledTimes(2));
  });

  it('a failed background refetch keeps the page and an open dialog mounted', async () => {
    api.getUser.mockResolvedValue(detail());
    const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } });
    const admin = { user_id: 'me', name: 'ক', role: 'r', is_super: false, permissions: ['users.view', 'users.reset_password'] as never };
    render(
      <QueryClientProvider client={qc}>
        <AdminContext.Provider value={{ admin, loading: false }}>
          <UserDetailView />
        </AdminContext.Provider>
      </QueryClientProvider>,
    );
    await userEvent.click(await screen.findByRole('button', { name: 'অস্থায়ী পাসওয়ার্ড দিন' }));
    await screen.findByRole('dialog');
    api.getUser.mockRejectedValue({ message: 'boom' });
    await qc.invalidateQueries({ queryKey: ['users'] });
    await waitFor(() => expect(qc.getQueryState(['users', 'detail', 'u1'])?.status).toBe('error'));
    expect(screen.getByRole('dialog')).toBeInTheDocument();
    expect(screen.queryByText('আবার চেষ্টা করুন')).toBeNull();
  });

  it('logout everywhere asks for a plain confirm', async () => {
    api.getUser.mockResolvedValue(detail());
    api.logoutEverywhere.mockResolvedValue(undefined);
    wrap(<UserDetailView />, ['users.view', 'users.reset_password']);
    await userEvent.click(await screen.findByRole('button', { name: 'সব device থেকে লগআউট' }));
    const dlg = await screen.findByRole('alertdialog');
    expect(within(dlg).queryByRole('textbox')).toBeNull();
    await userEvent.click(within(dlg).getByRole('button', { name: 'লগআউট করান' }));
    await waitFor(() => expect(api.logoutEverywhere).toHaveBeenCalledWith('u1'));
  });

  it('admin target: buttons disabled for non-super, enabled for super', async () => {
    api.getUser.mockResolvedValue(detail({ admin: { role_name: 'সাপোর্ট', is_super: false, disabled_at: null } }));
    const perms = ['users.view', 'users.reset_password', 'users.block'];
    const r = wrap(<UserDetailView />, perms);
    expect(await screen.findByText('অ্যাডমিন অ্যাকাউন্টে শুধু Super Admin এটা করতে পারেন')).toBeInTheDocument();
    expect(screen.getByRole('button', { name: 'অস্থায়ী পাসওয়ার্ড দিন' })).toBeDisabled();
    expect(screen.getByRole('button', { name: 'সব device থেকে লগআউট' })).toBeDisabled();
    expect(screen.getByRole('button', { name: 'Block করুন' })).toBeDisabled();
    r.unmount();
    wrap(<UserDetailView />, perms, { is_super: true });
    await waitFor(() => expect(screen.getByRole('button', { name: 'Block করুন' })).toBeEnabled());
    expect(screen.queryByText('অ্যাডমিন অ্যাকাউন্টে শুধু Super Admin এটা করতে পারেন')).toBeNull();
  });

  it('no danger zone on your own page', async () => {
    api.getUser.mockResolvedValue(detail());
    wrap(<UserDetailView />, ['users.view', 'users.reset_password', 'users.block'], { user_id: 'u1' });
    await screen.findByText('বন্ধু সমিতি', { selector: 'a' });
    expect(screen.queryByRole('button', { name: 'Block করুন' })).toBeNull();
    expect(screen.queryByRole('button', { name: 'অস্থায়ী পাসওয়ার্ড দিন' })).toBeNull();
  });
});
