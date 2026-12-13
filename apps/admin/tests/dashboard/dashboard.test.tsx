import { beforeEach, describe, expect, it, vi } from 'vitest';
import { fireEvent, render, screen, within } from '@testing-library/react';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { AdminContext } from '@/features/auth/use-admin';
import type { Dashboard } from '@/features/dashboard/api';

const api = vi.hoisted(() => ({ fetchDashboard: vi.fn(), fetchRecentAudit: vi.fn() }));
vi.mock('@/features/dashboard/api', () => api);

import { DashboardView } from '@/features/dashboard/dashboard-view';

const daily = (n: number) =>
  Array.from({ length: 30 }, (_, i) => ({ day: new Date(Date.UTC(2026, 10, 1 + i)).toISOString().slice(0, 10), users: i === 3 ? n : 0, committees: 0 }));

const base = (over: Partial<Dashboard> = {}): Dashboard => ({
  committees_total: 12,
  users_total: 345,
  committees_running: 7,
  draws_this_month: 9,
  daily: daily(2),
  recent_draws: [],
  ...over,
});

function wrap(perms: string[]) {
  const admin = { user_id: 'u', name: 'ক', role: 'r', is_super: false, permissions: perms as never };
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  return render(
    <QueryClientProvider client={qc}>
      <AdminContext.Provider value={{ admin, loading: false }}>
        <DashboardView />
      </AdminContext.Provider>
    </QueryClientProvider>,
  );
}

beforeEach(() => {
  api.fetchDashboard.mockReset();
  api.fetchRecentAudit.mockReset();
  api.fetchRecentAudit.mockResolvedValue({ rows: [], total: 0 });
});

describe('dashboard', () => {
  it('shows Bangla digits in the four stats', async () => {
    api.fetchDashboard.mockResolvedValue(base());
    wrap([]);
    expect(await screen.findByText('১২')).toBeInTheDocument();
    expect(screen.getByText('৩৪৫')).toBeInTheDocument();
    expect(screen.getByText('৭')).toBeInTheDocument();
    expect(screen.getByText('৯')).toBeInTheDocument();
    expect(screen.getByRole('group', { name: /নতুন ইউজার ২ জন/ })).toBeInTheDocument();
  });

  it('hides recent audit without audit.view', async () => {
    api.fetchDashboard.mockResolvedValue(base());
    wrap([]);
    await screen.findByText('১২');
    expect(screen.queryByText('সাম্প্রতিক অ্যাডমিন কাজ')).toBeNull();
    expect(api.fetchRecentAudit).not.toHaveBeenCalled();
  });

  it('shows recent audit with audit.view', async () => {
    api.fetchDashboard.mockResolvedValue(base());
    api.fetchRecentAudit.mockResolvedValue({
      rows: [{ id: '1', admin_id: 'a', admin_name: 'রহিম', action: 'user.block', target_type: 'user', target_id: 'x', target_label: 'করিম', detail: null, created_at: new Date().toISOString() }],
      total: 1,
    });
    wrap(['audit.view']);
    expect(await screen.findByText('ইউজার block')).toBeInTheDocument();
  });

  it('all-zero daily shows the empty state instead of the chart', async () => {
    api.fetchDashboard.mockResolvedValue(base({ daily: daily(0) }));
    wrap([]);
    expect(await screen.findByText('এখনো কোনো ডাটা নেই')).toBeInTheDocument();
    expect(screen.queryByRole('img')).toBeNull();
  });

  it('links recent draws to the committee page', async () => {
    api.fetchDashboard.mockResolvedValue(
      base({ recent_draws: [{ committee_id: 'c1', committee_name: 'আলফা', number: 3, winner_label: 'ক-১', pot: 100000, drawn_at: new Date().toISOString() }] }),
    );
    wrap([]);
    expect(await screen.findByRole('link', { name: /আলফা/ })).toHaveAttribute('href', '/committees/view?id=c1');
  });

  it.each(['focus', 'mouseEnter'] as const)('%s on a day shows the Bangla tooltip and labels the day', async (ev) => {
    api.fetchDashboard.mockResolvedValue(base());
    wrap([]);
    const days = await screen.findAllByTestId('chart-day');
    const day = days[3];
    expect(day).toHaveAttribute('aria-label', '৪ নভেম্বর ২০২৬: নতুন ইউজার ২, নতুন কমিটি ০');
    expect(day).not.toHaveAttribute('aria-hidden');
    expect(screen.queryByRole('tooltip')).toBeNull();
    fireEvent[ev](day);
    const tip = screen.getByRole('tooltip');
    expect(within(tip).getByText('৪ নভেম্বর ২০২৬')).toBeInTheDocument();
    expect(within(tip).getByText('নতুন ইউজার: ২')).toBeInTheDocument();
    expect(within(tip).getByText('নতুন কমিটি: ০')).toBeInTheDocument();
    expect(day).toHaveAttribute('aria-describedby', tip.id);
  });
});
