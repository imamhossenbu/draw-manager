import { beforeEach, describe, expect, it, vi } from 'vitest';
import { render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { AdminContext } from '@/features/auth/use-admin';
import { nav } from '../auth/mocks';

const api = vi.hoisted(() => ({
  PAGE_SIZE: 25,
  STATUS_LABEL: { setup: 'প্রস্তুতি', running: 'চলমান', finished: 'শেষ' },
  MODE_LABEL: { per_draw: 'প্রতি ড্র', daily: 'দৈনিক' },
  listCommittees: vi.fn(),
  getCommittee: vi.fn(),
  getPayments: vi.fn(),
  getActivity: vi.fn(),
  setCommitteeBlocked: vi.fn(),
  changeManager: vi.fn(),
}));
vi.mock('@/features/committees/api', () => api);
vi.mock('next/navigation', async () => {
  const { nav } = await import('../auth/mocks');
  return { useRouter: () => nav, usePathname: () => '/committees', useSearchParams: () => nav.search };
});

import { CommitteeDetailView } from '@/features/committees/committee-detail';
import { CommitteeList } from '@/features/committees/committee-list';

function wrap(ui: React.ReactElement, perms: string[]) {
  const admin = { user_id: 'u', name: 'ক', role: 'r', is_super: false, permissions: perms as never };
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  return render(
    <QueryClientProvider client={qc}>
      <AdminContext.Provider value={{ admin, loading: false }}>{ui}</AdminContext.Provider>
    </QueryClientProvider>,
  );
}

const committee = (over = {}) => ({
  id: 'c1', name: 'বন্ধু সমিতি', join_code: 'ABC123', status: 'running', kisti_mode: 'per_draw', installment: 1000,
  draw_amount: 10000, cadence: 'monthly_day', cadence_value: 5, unpaid_rule: 'warn', is_blocked: false,
  created_at: '2026-11-01T00:00:00Z', started_at: null, manager_id: 'm1', manager_name: 'করিম', manager_phone: '01712345678', ...over,
});
const detail = (over = {}) => ({
  committee: committee(),
  members: [
    { id: 'a', user_id: 'u1', display_name: 'রহিম', phone: '01711111111', role: 'member', status: 'approved', has_app: true, shares: [] },
    { id: 'b', user_id: null, display_name: 'অফলাইন জন', phone: null, role: 'member', status: 'approved', has_app: false, shares: [] },
  ],
  rounds: [{ id: 'r1', number: 1, scheduled_date: '2026-11-05', status: 'drawn', pot: 10000, winner_label: 'ক', drawn_at: 'x', payout_given_at: null, payout_method: null }],
  cancelled: [],
  manager_candidates: [{ user_id: 'u1', display_name: 'রহিম', phone: '01711111111' }],
  ...over,
});

beforeEach(() => {
  Object.values(api).forEach((v) => typeof v === 'function' && 'mockReset' in v && v.mockReset());
  nav.search = new URLSearchParams();
  nav.replace.mockReset();
});

describe('committee list', () => {
  it('shows rows with status and blocked badge, and the empty state', async () => {
    api.listCommittees.mockResolvedValue({
      rows: [{ id: 'c1', name: 'বন্ধু সমিতি', join_code: 'ABC123', status: 'finished', kisti_mode: 'daily', is_blocked: true, manager_id: 'm', manager_name: 'করিম', manager_phone: null, members: 12, shares: 12, rounds_drawn: 3, rounds_total: 12, created_at: '2026-11-01T00:00:00Z' }],
      total: 1,
    });
    wrap(<CommitteeList />, ['committees.view']);
    expect((await screen.findAllByText('বন্ধু সমিতি')).length).toBeGreaterThan(0);
    expect(screen.getAllByText('বন্ধ').length).toBeGreaterThan(0);
    expect(screen.getAllByText('দৈনিক').length).toBeGreaterThan(0);
  });

  it('passes URL filters and page to the query; invalid page falls back to 1', async () => {
    api.listCommittees.mockResolvedValue({ rows: [], total: 0 });
    nav.search = new URLSearchParams('q=বন্ধু&status=running&mode=daily&blocked=true&page=3');
    const r = wrap(<CommitteeList />, ['committees.view']);
    await waitFor(() =>
      expect(api.listCommittees).toHaveBeenCalledWith({ q: 'বন্ধু', status: 'running', mode: 'daily', blocked: 'true', page: 3 }),
    );
    r.unmount();
    api.listCommittees.mockClear();
    nav.search = new URLSearchParams('page=abc');
    wrap(<CommitteeList />, ['committees.view']);
    await waitFor(() => expect(api.listCommittees).toHaveBeenCalledWith({ q: '', status: '', mode: '', blocked: '', page: 1 }));
  });

  it('changing a filter replaces the URL without page', async () => {
    api.listCommittees.mockResolvedValue({ rows: [], total: 0 });
    nav.search = new URLSearchParams('status=running&page=3');
    wrap(<CommitteeList />, ['committees.view']);
    await userEvent.click(await screen.findByRole('combobox', { name: 'কিস্তির ধরন' }));
    await userEvent.click(await screen.findByRole('option', { name: 'দৈনিক' }));
    expect(nav.replace).toHaveBeenCalledWith('/committees?status=running&mode=daily');
  });

  it('shows the shares count', async () => {
    api.listCommittees.mockResolvedValue({
      rows: [{ id: 'c1', name: 'ক', join_code: 'X', status: 'running', kisti_mode: 'daily', is_blocked: false, manager_id: null, manager_name: null, manager_phone: null, members: 12, shares: 15, rounds_drawn: 0, rounds_total: 1, created_at: '2026-11-01T00:00:00Z' }],
      total: 1,
    });
    wrap(<CommitteeList />, ['committees.view']);
    expect(await screen.findByRole('columnheader', { name: 'শেয়ার' })).toBeInTheDocument();
    expect((await screen.findAllByText('১৫')).length).toBeGreaterThan(0);
  });

  it('shows the empty state', async () => {
    api.listCommittees.mockResolvedValue({ rows: [], total: 0 });
    wrap(<CommitteeList />, ['committees.view']);
    expect(await screen.findByText('এখনো কোনো কমিটি নেই')).toBeInTheDocument();
  });
});

describe('committee detail', () => {
  it('hides Block without committees.block', async () => {
    nav.search = new URLSearchParams('id=c1');
    api.getCommittee.mockResolvedValue(detail());
    wrap(<CommitteeDetailView />, ['committees.view']);
    await screen.findByText('জয়েন কোড');
    expect(screen.queryByRole('button', { name: 'Block করুন' })).toBeNull();
    expect(screen.queryByRole('button', { name: 'ম্যানেজার বদলান' })).toBeNull();
  });

  it('marks offline members with "অ্যাপ নেই"', async () => {
    nav.search = new URLSearchParams('id=c1');
    api.getCommittee.mockResolvedValue(detail());
    wrap(<CommitteeDetailView />, ['committees.view']);
    expect((await screen.findAllByText('অ্যাপ নেই')).length).toBeGreaterThan(0);
  });

  it('shows not-found without ?id= and on NOT_FOUND', async () => {
    wrap(<CommitteeDetailView />, ['committees.view']);
    expect(await screen.findByText('কমিটি পাওয়া যায়নি')).toBeInTheDocument();
    expect(screen.getByRole('link', { name: /কমিটির তালিকা/ })).toHaveAttribute('href', '/committees');
  });

  it('NOT_FOUND from the server shows the same state', async () => {
    nav.search = new URLSearchParams('id=zzz');
    api.getCommittee.mockRejectedValue({ hint: 'NOT_FOUND', message: 'x' });
    wrap(<CommitteeDetailView />, ['committees.view']);
    expect(await screen.findByText('কমিটি পাওয়া যায়নি')).toBeInTheDocument();
  });

  it('daily payments show "২৫/৩০ দিন"', async () => {
    nav.search = new URLSearchParams('id=c1');
    api.getCommittee.mockResolvedValue(detail({ committee: committee({ kisti_mode: 'daily' }) }));
    api.getPayments.mockResolvedValue({
      mode: 'daily', period_from: '2026-11-01', period_to: '2026-11-30',
      rows: [{ share_id: 's1', label: 'ক', member_name: 'রহিম', paid: false, amount: null, paid_on: null, method: null, days_paid: 25, days_total: 30 }],
    });
    wrap(<CommitteeDetailView />, ['committees.view']);
    await userEvent.click(await screen.findByRole('tab', { name: /কিস্তি/ }));
    expect((await screen.findAllByText('২৫/৩০ দিন')).length).toBeGreaterThan(0);
    expect(api.getPayments).toHaveBeenCalledWith('c1', 'r1');
  });

  it('daily payments with null days and period show dashes, not ০/০ or 1970', async () => {
    nav.search = new URLSearchParams('id=c1');
    api.getCommittee.mockResolvedValue(detail({ committee: committee({ kisti_mode: 'daily' }) }));
    api.getPayments.mockResolvedValue({
      mode: 'daily', period_from: null, period_to: null,
      rows: [{ share_id: 's1', label: 'ক', member_name: 'রহিম', paid: false, amount: null, paid_on: null, method: null, days_paid: null, days_total: null }],
    });
    wrap(<CommitteeDetailView />, ['committees.view']);
    await userEvent.click(await screen.findByRole('tab', { name: /কিস্তি/ }));
    expect(await screen.findByText('সময়কাল: —')).toBeInTheDocument();
    expect(screen.queryByText(/০\/০/)).toBeNull();
    expect(screen.queryByText(/১৯৭০/)).toBeNull();
  });

  it('change manager: button disabled with no candidates', async () => {
    nav.search = new URLSearchParams('id=c1');
    api.getCommittee.mockResolvedValue(detail({ manager_candidates: [] }));
    wrap(<CommitteeDetailView />, ['committees.view', 'committees.set_manager']);
    await userEvent.click(await screen.findByRole('button', { name: 'ম্যানেজার বদলান' }));
    const dlg = await screen.findByRole('dialog');
    expect(within(dlg).getByText('অ্যাপ-ওয়ালা অনুমোদিত সদস্য নেই')).toBeInTheDocument();
    expect(within(dlg).getByRole('button', { name: 'ম্যানেজার বদলান' })).toBeDisabled();
  });

  it('block confirm calls the RPC', async () => {
    nav.search = new URLSearchParams('id=c1');
    api.getCommittee.mockResolvedValue(detail());
    api.setCommitteeBlocked.mockResolvedValue(undefined);
    wrap(<CommitteeDetailView />, ['committees.view', 'committees.block']);
    await userEvent.click(await screen.findByRole('button', { name: 'Block করুন' }));
    const dlg = await screen.findByRole('alertdialog');
    expect(within(dlg).getByText('"বন্ধু সমিতি" block করবেন?')).toBeInTheDocument();
    await userEvent.click(within(dlg).getByRole('button', { name: 'Block করুন' }));
    await waitFor(() => expect(api.setCommitteeBlocked).toHaveBeenCalledWith('c1', true));
  });
});
