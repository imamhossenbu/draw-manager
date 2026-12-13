import { beforeEach, describe, expect, it, vi } from 'vitest';
import { render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { AdminContext } from '@/features/auth/use-admin';
import { nav } from '../auth/mocks';

const api = vi.hoisted(() => ({ PAGE_SIZE: 25, listAudit: vi.fn(), listAuditAdmins: vi.fn() }));
vi.mock('@/features/audit/api', () => api);
vi.mock('next/navigation', async () => {
  const { nav } = await import('../auth/mocks');
  return { useRouter: () => nav, usePathname: () => '/audit', useSearchParams: () => nav.search };
});

import { AuditList } from '@/features/audit/audit-list';
import { ACTION_LABELS, actionLabel } from '@/features/audit/action-labels';

function wrap(perms: string[] = ['audit.view']) {
  const admin = { user_id: 'me', name: 'ক', role: 'r', is_super: false, permissions: perms as never };
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  return render(
    <QueryClientProvider client={qc}>
      <AdminContext.Provider value={{ admin, loading: false }}>
        <AuditList />
      </AdminContext.Provider>
    </QueryClientProvider>,
  );
}

const row = (over = {}) => ({
  id: '1', admin_id: 'a1', admin_name: 'রহিম', action: 'user.block', target_type: 'user', target_id: 'u9',
  target_label: 'করিম', detail: { reason: 'spam' }, created_at: '2026-12-10T05:00:00Z', ...over,
});

beforeEach(() => {
  api.listAudit.mockReset();
  api.listAuditAdmins.mockReset();
  api.listAuditAdmins.mockResolvedValue([{ id: 'a1', name: 'রহিম' }]);
  nav.replace.mockReset();
  nav.search = new URLSearchParams();
});

describe('action labels', () => {
  it('maps known keys, unknown falls back to the raw key', () => {
    expect(ACTION_LABELS['committee.block']).toBe('কমিটি block');
    expect(actionLabel('user.password_reset')).toBe('অস্থায়ী পাসওয়ার্ড');
    expect(actionLabel('weird.thing')).toBe('weird.thing');
  });
});

describe('AuditList', () => {
  it('shows the Bangla label, raw key for unknown actions, and links targets', async () => {
    api.listAudit.mockResolvedValue({
      rows: [row(), row({ id: '2', action: 'weird.thing', target_type: 'committee', target_id: 'c1', target_label: 'সমিতি' }),
        row({ id: '3', action: 'role.create', target_type: 'role', target_id: 'r1', target_label: 'সাপোর্ট' })],
      total: 3,
    });
    wrap();
    expect((await screen.findAllByText('weird.thing')).length).toBeGreaterThan(0);
    expect(screen.queryAllByText('user.block').length).toBe(0);
    expect(screen.getAllByText('ইউজার block').length).toBeGreaterThan(0);
    const u = screen.getAllByRole('link', { name: 'করিম' })[0];
    expect(u).toHaveAttribute('href', '/users/view?id=u9');
    expect(screen.getAllByRole('link', { name: 'সমিতি' })[0]).toHaveAttribute('href', '/committees/view?id=c1');
    expect(screen.queryByRole('link', { name: 'সাপোর্ট' })).toBeNull();
  });

  it('reads filters from the URL and passes them to the api', async () => {
    nav.search = new URLSearchParams('admin=11111111-1111-4111-8111-111111111111&action=user.block&from=2026-12-01&to=2026-12-10&page=2');
    api.listAudit.mockResolvedValue({ rows: [], total: 0 });
    wrap();
    await waitFor(() =>
      expect(api.listAudit).toHaveBeenCalledWith({ admin: '11111111-1111-4111-8111-111111111111', action: 'user.block', from: '2026-12-01', to: '2026-12-10', page: 2 }),
    );
    expect(await screen.findByText('কিছু পাওয়া যায়নি')).toBeInTheDocument();
  });

  it('drops invalid URL params and the date pickers show their empty state', async () => {
    nav.search = new URLSearchParams('from=abc&to=2026-02-31&admin=a1&page=1.5');
    api.listAudit.mockResolvedValue({ rows: [], total: 0 });
    wrap();
    await waitFor(() => expect(api.listAudit).toHaveBeenCalledWith({ admin: '', action: '', from: '', to: '', page: 1 }));
    expect(screen.getAllByText('তারিখ বাছুন').length).toBe(2);
    expect(document.body.textContent).not.toContain('NaN');
  });

  it('swaps a reversed date range', async () => {
    nav.search = new URLSearchParams('from=2026-12-10&to=2026-12-01');
    api.listAudit.mockResolvedValue({ rows: [], total: 0 });
    wrap();
    await waitFor(() => expect(api.listAudit).toHaveBeenCalledWith({ admin: '', action: '', from: '2026-12-01', to: '2026-12-10', page: 1 }));
  });

  it('picking an action writes it to the URL and resets the page', async () => {
    nav.search = new URLSearchParams('page=3');
    api.listAudit.mockResolvedValue({ rows: [], total: 0 });
    wrap();
    await userEvent.click(await screen.findByRole('combobox', { name: 'কাজ' }));
    await userEvent.click(screen.getByRole('option', { name: 'ইউজার block' }));
    expect(nav.replace).toHaveBeenCalledWith('/audit?action=user.block');
  });

  it('opens a detail drawer: from→to table for app_config.update', async () => {
    api.listAudit.mockResolvedValue({
      rows: [row({ action: 'app_config.update', target_type: 'app_config', target_label: null, detail: { latest_version: { from: '1.0.0', to: '1.1.0' } } })],
      total: 1,
    });
    wrap();
    await userEvent.click((await screen.findAllByText('অ্যাপ সেটিং বদল'))[0]);
    const dlg = await screen.findByRole('dialog');
    expect(within(dlg).getByText('latest_version')).toBeInTheDocument();
    expect(within(dlg).getByText('1.0.0')).toBeInTheDocument();
    expect(within(dlg).getByText('1.1.0')).toBeInTheDocument();
  });

  it('drawer shows key/value for other actions', async () => {
    api.listAudit.mockResolvedValue({ rows: [row()], total: 1 });
    wrap();
    await userEvent.click((await screen.findAllByText('ইউজার block'))[0]);
    const dlg = await screen.findByRole('dialog');
    expect(within(dlg).getByText('reason')).toBeInTheDocument();
    expect(within(dlg).getByText('spam')).toBeInTheDocument();
  });

  it('shows an error with retry', async () => {
    api.listAudit.mockRejectedValueOnce({ message: 'x' }).mockResolvedValue({ rows: [], total: 0 });
    wrap();
    await userEvent.click(await screen.findByRole('button', { name: 'আবার চেষ্টা করুন' }));
    expect(await screen.findByText('এখনো কোনো কাজ নেই')).toBeInTheDocument();
  });

  it('is gated by audit.view', () => {
    wrap([]);
    expect(screen.getByText('এই পেজ দেখার অনুমতি নেই')).toBeInTheDocument();
  });
});
