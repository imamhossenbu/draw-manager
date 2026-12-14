import { beforeEach, describe, expect, it, vi } from 'vitest';
import { render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { AdminContext } from '@/features/auth/use-admin';
import { nav } from '../auth/mocks';

const api = vi.hoisted(() => ({
  listTeam: vi.fn(), listRoles: vi.fn(), addAdmin: vi.fn(), updateAdmin: vi.fn(),
  removeAdmin: vi.fn(), saveRole: vi.fn(), deleteRole: vi.fn(),
}));
vi.mock('@/features/team/api', () => api);
vi.mock('next/navigation', async () => {
  const { nav } = await import('../auth/mocks');
  return { useRouter: () => nav, usePathname: () => '/team', useSearchParams: () => nav.search };
});

import { TeamPage } from '@/features/team/team-page';

const ALL = ['committees.view', 'users.view', 'users.reset_password', 'users.block', 'committees.block', 'committees.set_manager', 'broadcast', 'app_control', 'audit.view', 'admins.manage'];

function wrap(over: { is_super?: boolean; permissions?: string[] } = {}) {
  const admin = { user_id: 'me', name: 'আমি', role: 'ম্যানেজার', is_super: false, permissions: ['admins.manage', 'users.view'] as never, ...over } as never;
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  return render(
    <QueryClientProvider client={qc}>
      <AdminContext.Provider value={{ admin, loading: false }}>
        <TeamPage />
      </AdminContext.Provider>
    </QueryClientProvider>,
  );
}

const SUPER = { id: 'rs', name: 'Super Admin', description: null, is_locked: true, permissions: ALL, admin_count: 1 };
const SUP = { id: 'r1', name: 'সাপোর্ট', description: 'দেখা', is_locked: false, permissions: ['users.view'], admin_count: 1 };
const BIG = { id: 'r2', name: 'ব্রডকাস্টার', description: null, is_locked: false, permissions: ['users.view', 'broadcast'], admin_count: 0 };
const MINE = { id: 'rm', name: 'ম্যানেজার', description: null, is_locked: false, permissions: ['admins.manage', 'users.view'], admin_count: 1 };

const member = (over = {}) => ({
  user_id: 'x1', full_name: 'করিম', phone: '+8801712345678', role_id: 'r1', role_name: 'সাপোর্ট', is_super: false,
  disabled_at: null, invited_by_name: 'আমি', created_at: '2026-12-01T00:00:00Z', ...over,
});
const ME = member({ user_id: 'me', full_name: 'আমি', phone: '+8801811111111', role_id: 'rm', role_name: 'ম্যানেজার' });
const SUPERM = member({ user_id: 's1', full_name: 'মালিক', phone: '+8801911111111', role_id: 'rs', role_name: 'Super Admin', is_super: true });
const BIGM = member({ user_id: 'b1', full_name: 'বড়', phone: '+8801611111111', role_id: 'r2', role_name: 'ব্রডকাস্টার' });

beforeEach(() => {
  Object.values(api).forEach((f) => f.mockReset());
  nav.search = new URLSearchParams();
  api.listTeam.mockResolvedValue([ME, SUPERM, member(), BIGM]);
  api.listRoles.mockResolvedValue([SUPER, SUP, BIG, MINE]);
});


describe('admins tab', () => {
  it('own row, super rows and rows above the caller have no action buttons; others do', async () => {
    wrap();
    await screen.findAllByText('করিম');
    expect(screen.getAllByRole('button', { name: 'সরান: করিম' }).length).toBeGreaterThan(0);
    expect(screen.queryByRole('button', { name: 'সরান: আমি' })).toBeNull();
    expect(screen.queryByRole('button', { name: 'সরান: মালিক' })).toBeNull();
    expect(screen.queryByRole('button', { name: 'সরান: বড়' })).toBeNull();
    expect(screen.queryByRole('button', { name: 'রোল বদলান: আমি' })).toBeNull();
  });

  it('a super caller can act on any non-self admin, bigger roles included', async () => {
    wrap({ is_super: true, permissions: ALL });
    await screen.findAllByText('করিম');
    expect(screen.getAllByRole('button', { name: 'সরান: বড়' }).length).toBeGreaterThan(0);
    expect(screen.getAllByRole('button', { name: 'সরান: মালিক' }).length).toBeGreaterThan(0);
    expect(screen.queryByRole('button', { name: 'সরান: আমি' })).toBeNull();
  });

  it('remove needs the phone typed (any format) and calls removeAdmin', async () => {
    api.removeAdmin.mockResolvedValue(undefined);
    wrap();
    await userEvent.click((await screen.findAllByRole('button', { name: 'সরান: করিম' }))[0]);
    const dlg = await screen.findByRole('alertdialog');
    const confirm = within(dlg).getByRole('button', { name: 'সরান' });
    expect(confirm).toBeDisabled();
    await userEvent.type(within(dlg).getByRole('textbox'), '০১৭১২৩৪৫৬৭৮');
    await userEvent.click(confirm);
    await waitFor(() => expect(api.removeAdmin).toHaveBeenCalledWith('x1'));
  });

  it('disable toggles via updateAdmin(null role, true)', async () => {
    api.updateAdmin.mockResolvedValue(undefined);
    wrap();
    await userEvent.click((await screen.findAllByRole('button', { name: 'নিষ্ক্রিয় করুন: করিম' }))[0]);
    const dlg = await screen.findByRole('alertdialog');
    await userEvent.click(within(dlg).getByRole('button', { name: 'নিষ্ক্রিয় করুন' }));
    await waitFor(() => expect(api.updateAdmin).toHaveBeenCalledWith('x1', null, true));
  });

  it('role change dialog only offers roles within the caller permissions', async () => {
    api.updateAdmin.mockResolvedValue(undefined);
    wrap();
    await userEvent.click((await screen.findAllByRole('button', { name: 'রোল বদলান: করিম' }))[0]);
    const dlg = await screen.findByRole('dialog');
    await userEvent.click(within(dlg).getByRole('combobox', { name: 'রোল' }));
    expect(screen.queryByRole('option', { name: 'ব্রডকাস্টার' })).toBeNull();
    expect(screen.queryByRole('option', { name: 'Super Admin' })).toBeNull();
    await userEvent.click(screen.getByRole('option', { name: 'ম্যানেজার' }));
    await userEvent.click(within(dlg).getByRole('button', { name: 'সংরক্ষণ করুন' }));
    await waitFor(() => expect(api.updateAdmin).toHaveBeenCalledWith('x1', 'rm', null));
  });
});

describe('add admin dialog', () => {
  it('validates the phone inline, then submits and shows a server hint inline', async () => {
    api.addAdmin.mockRejectedValue({ hint: 'NOT_APP_USER' });
    wrap();
    await userEvent.click(await screen.findByRole('button', { name: 'অ্যাডমিন যোগ করুন' }));
    const dlg = await screen.findByRole('dialog');
    await userEvent.type(within(dlg).getByLabelText('ফোন নম্বর'), '123');
    await userEvent.click(within(dlg).getByRole('button', { name: 'যোগ করুন' }));
    expect(await within(dlg).findByText('ফোন নম্বর ঠিক নয়')).toBeInTheDocument();
    expect(api.addAdmin).not.toHaveBeenCalled();

    await userEvent.clear(within(dlg).getByLabelText('ফোন নম্বর'));
    await userEvent.type(within(dlg).getByLabelText('ফোন নম্বর'), '01712345678');
    await userEvent.click(within(dlg).getByRole('combobox', { name: 'রোল' }));
    expect(screen.queryByRole('option', { name: 'ব্রডকাস্টার' })).toBeNull();
    await userEvent.click(screen.getByRole('option', { name: 'সাপোর্ট' }));
    await userEvent.click(within(dlg).getByRole('button', { name: 'যোগ করুন' }));
    await waitFor(() => expect(api.addAdmin).toHaveBeenCalledWith('01712345678', 'r1'));
    expect(await within(dlg).findByText('এই ব্যক্তি অ্যাপ ব্যবহারকারী নন')).toBeInTheDocument();
  });
});

async function openRoles() {
  wrap();
  await userEvent.click(await screen.findByRole('tab', { name: /রোল/ }));
}

describe('roles tab', () => {
  it('locked role has no edit/delete; own role has no edit; role above caller has none', async () => {
    await openRoles();
    await screen.findByText('সাপোর্ট');
    expect(screen.queryByRole('button', { name: 'সম্পাদনা: Super Admin' })).toBeNull();
    expect(screen.queryByRole('button', { name: 'মুছুন: Super Admin' })).toBeNull();
    expect(screen.queryByRole('button', { name: 'সম্পাদনা: ম্যানেজার' })).toBeNull(); // own role
    expect(screen.queryByRole('button', { name: 'সম্পাদনা: ব্রডকাস্টার' })).toBeNull(); // exceeds
    expect(screen.getByRole('button', { name: 'সম্পাদনা: সাপোর্ট' })).toBeInTheDocument();
  });

  it('editor disables permissions the non-super caller lacks, with the hint', async () => {
    await openRoles();
    await userEvent.click(screen.getByRole('button', { name: 'নতুন রোল' }));
    const dlg = await screen.findByRole('dialog');
    expect(within(dlg).getByRole('checkbox', { name: /ঘোষণা পাঠানো/ })).toBeDisabled();
    expect(within(dlg).getByRole('checkbox', { name: /ইউজার দেখা/ })).toBeEnabled();
    expect(within(dlg).getAllByText('আপনার নিজের এই অনুমতি নেই').length).toBe(8);
  });

  it('super caller can tick every permission', async () => {
    wrap({ is_super: true, permissions: ALL });
    await userEvent.click(await screen.findByRole('tab', { name: /রোল/ }));
    await userEvent.click(screen.getByRole('button', { name: 'নতুন রোল' }));
    const dlg = await screen.findByRole('dialog');
    expect(within(dlg).getByRole('checkbox', { name: /ঘোষণা পাঠানো/ })).toBeEnabled();
  });

  it('role editor name and description show placeholders', async () => {
    await openRoles();
    await userEvent.click(screen.getByRole('button', { name: 'নতুন রোল' }));
    const dlg = await screen.findByRole('dialog');
    expect(within(dlg).getByLabelText('নাম')).toHaveAttribute('placeholder');
    expect(within(dlg).getByLabelText('বিবরণ')).toHaveAttribute('placeholder');
  });

  it('validates the name: empty, too long, duplicate (case-insensitive)', async () => {
    await openRoles();
    await userEvent.click(screen.getByRole('button', { name: 'নতুন রোল' }));
    const dlg = await screen.findByRole('dialog');
    const save = within(dlg).getByRole('button', { name: 'সংরক্ষণ করুন' });
    await userEvent.click(save);
    expect(await within(dlg).findByText('রোলের নাম লিখুন')).toBeInTheDocument();
    await userEvent.type(within(dlg).getByLabelText('নাম'), 'x'.repeat(41));
    await userEvent.click(save);
    expect(await within(dlg).findByText('নাম ৪০ অক্ষরের বেশি হতে পারবে না')).toBeInTheDocument();
    await userEvent.clear(within(dlg).getByLabelText('নাম'));
    await userEvent.type(within(dlg).getByLabelText('নাম'), ' সাপোর্ট ');
    await userEvent.click(save);
    expect(await within(dlg).findByText('এই নামে আগেই একটা role আছে')).toBeInTheDocument();
    expect(api.saveRole).not.toHaveBeenCalled();
  });

  it('creates a role and maps unique-violation to the Bangla message', async () => {
    api.saveRole.mockRejectedValueOnce({ code: '23505', message: 'duplicate key' }).mockResolvedValue('new');
    await openRoles();
    await userEvent.click(screen.getByRole('button', { name: 'নতুন রোল' }));
    const dlg = await screen.findByRole('dialog');
    await userEvent.type(within(dlg).getByLabelText('নাম'), 'নতুন');
    await userEvent.click(within(dlg).getByRole('checkbox', { name: /ইউজার দেখা/ }));
    await userEvent.click(within(dlg).getByRole('button', { name: 'সংরক্ষণ করুন' }));
    expect(await within(dlg).findByText('এই নামে আগেই একটা role আছে')).toBeInTheDocument();
    await userEvent.click(within(dlg).getByRole('button', { name: 'সংরক্ষণ করুন' }));
    await waitFor(() => expect(api.saveRole).toHaveBeenLastCalledWith({ id: undefined, name: 'নতুন', description: '', permissions: ['users.view'] }));
  });

  it('delete needs the role name typed; ROLE_IN_USE shows the Bangla message in the dialog', async () => {
    api.deleteRole.mockRejectedValue({ hint: 'ROLE_IN_USE' });
    await openRoles();
    await userEvent.click(screen.getByRole('button', { name: 'মুছুন: সাপোর্ট' }));
    const dlg = await screen.findByRole('alertdialog');
    const confirm = within(dlg).getByRole('button', { name: 'মুছুন' });
    expect(confirm).toBeDisabled();
    await userEvent.type(within(dlg).getByRole('textbox'), 'সাপোর্ট');
    await userEvent.click(confirm);
    expect(await within(dlg).findByText('এই রোল কারও নামে আছে, আগে তাদের রোল বদলান')).toBeInTheDocument();
    expect(api.deleteRole).toHaveBeenCalledWith('r1');
  });
});
