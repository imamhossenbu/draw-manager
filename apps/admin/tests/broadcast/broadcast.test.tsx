import { beforeEach, describe, expect, it, vi } from 'vitest';
import { render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { AdminContext } from '@/features/auth/use-admin';
import { nav } from '../auth/mocks';

const api = vi.hoisted(() => ({
  audience: vi.fn(),
  pickCommittees: vi.fn(),
  sendBroadcast: vi.fn(),
  listBroadcasts: vi.fn(),
}));
vi.mock('@/features/broadcast/api', async () => ({
  ...(await vi.importActual<typeof import('@/features/broadcast/api')>('@/features/broadcast/api')),
  ...api,
}));
vi.mock('next/navigation', async () => {
  const { nav } = await import('../auth/mocks');
  return { useRouter: () => nav, usePathname: () => '/broadcast', useSearchParams: () => nav.search };
});

import { BroadcastPage } from '@/features/broadcast/broadcast-page';
import { ToastViewport } from '@/components/ui';

function wrap(perms: string[] = ['broadcast']) {
  const admin = { user_id: 'me', name: 'ক', role: 'r', is_super: false, permissions: perms as never };
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  return render(
    <QueryClientProvider client={qc}>
      <AdminContext.Provider value={{ admin, loading: false }}>
        <BroadcastPage />
        <ToastViewport />
      </AdminContext.Provider>
    </QueryClientProvider>,
  );
}

beforeEach(() => {
  Object.values(api).forEach((v) => typeof v === 'function' && 'mockReset' in v && v.mockReset());
  nav.search = new URLSearchParams();
  api.listBroadcasts.mockResolvedValue({ rows: [], total: 0 });
  api.audience.mockResolvedValue(12);
  api.pickCommittees.mockResolvedValue([{ id: 'c1', name: 'বন্ধু সমিতি', join_code: 'AB12CD' }]);
});

const send = () => screen.getByRole('button', { name: 'পাঠান' });

async function fill(user: ReturnType<typeof userEvent.setup>) {
  await user.type(screen.getByLabelText('শিরোনাম'), 'নতুন খবর');
  await user.type(screen.getByLabelText('বার্তা'), 'বিস্তারিত');
}

describe('broadcast form', () => {
  it('title and body show placeholders', () => {
    wrap();
    expect(screen.getByLabelText('শিরোনাম')).toHaveAttribute('placeholder');
    expect(screen.getByLabelText('বার্তা')).toHaveAttribute('placeholder');
  });

  it('disables send while title or body is empty, shows audience and counters', async () => {
    const user = userEvent.setup();
    wrap();
    expect(send()).toBeDisabled();
    await user.type(screen.getByLabelText('শিরোনাম'), 'abc');
    expect(screen.getByText('৩/১২০')).toBeInTheDocument();
    expect(send()).toBeDisabled();
    await user.type(screen.getByLabelText('বার্তা'), 'xy');
    expect(screen.getByText('২/১০০০')).toBeInTheDocument();
    expect(await screen.findByText('১২ জন পাবেন')).toBeInTheDocument();
    expect(send()).toBeEnabled();
  });

  it('committees target: send disabled until a committee is chosen', async () => {
    const user = userEvent.setup();
    wrap();
    await fill(user);
    await user.click(screen.getByRole('combobox', { name: 'কাদের পাঠাবেন' }));
    await user.click(screen.getByRole('option', { name: 'বাছাই করা কমিটি' }));
    expect(send()).toBeDisabled();
    expect(api.audience).not.toHaveBeenCalledWith('committees', []);
    await user.click(await screen.findByRole('button', { name: /বন্ধু সমিতি/ }));
    expect(screen.getByRole('button', { name: 'সরান: বন্ধু সমিতি' })).toBeInTheDocument();
    await waitFor(() => expect(api.audience).toHaveBeenCalledWith('committees', ['c1']));
    expect(await screen.findByText('১২ জন পাবেন')).toBeInTheDocument();
    expect(send()).toBeEnabled();
    await user.click(screen.getByRole('button', { name: 'সরান: বন্ধু সমিতি' }));
    expect(send()).toBeDisabled();
  });

  it('audience 0 shows কেউ পাবেন না and disables send', async () => {
    api.audience.mockResolvedValue(0);
    const user = userEvent.setup();
    wrap();
    await fill(user);
    expect(await screen.findByText('কেউ পাবেন না')).toBeInTheDocument();
    expect(send()).toBeDisabled();
  });

  // Runs before the success test: toasts live in a module store and would leak between tests.
  it('a failed send keeps the dialog open with the message, keeps the form, no toast, no refetch', async () => {
    api.sendBroadcast.mockRejectedValue({ hint: 'NO_AUDIENCE', message: 'x' });
    const user = userEvent.setup();
    wrap();
    await fill(user);
    await screen.findByText('১২ জন পাবেন');
    await user.click(send());
    await screen.findByRole('alertdialog');
    const before = api.listBroadcasts.mock.calls.length;
    await user.click(screen.getAllByRole('button', { name: 'পাঠান' }).at(-1)!);
    expect(await screen.findByText('এই নির্বাচনে কোনো প্রাপক নেই')).toBeInTheDocument();
    expect(screen.getByRole('alertdialog')).toBeInTheDocument();
    expect(screen.getByLabelText('শিরোনাম')).toHaveValue('নতুন খবর');
    expect(screen.getByLabelText('বার্তা')).toHaveValue('বিস্তারিত');
    expect(screen.queryByText(/জনকে পাঠানো হয়েছে/)).not.toBeInTheDocument();
    expect(api.listBroadcasts.mock.calls.length).toBe(before);
  });

  it('confirms with the count, sends, clears the form, refetches history and toasts', async () => {
    api.sendBroadcast.mockResolvedValue({ id: 'b1', sent_count: 12 });
    const user = userEvent.setup();
    wrap();
    await fill(user);
    await screen.findByText('১২ জন পাবেন');
    const before = api.listBroadcasts.mock.calls.length;
    await user.click(send());
    const dlg = await screen.findByRole('alertdialog');
    expect(dlg).toHaveTextContent('এখনই ১২ জনকে পাঠাবেন?');
    expect(api.sendBroadcast).not.toHaveBeenCalled();
    await user.click(screen.getAllByRole('button', { name: 'পাঠান' }).at(-1)!);
    await waitFor(() =>
      expect(api.sendBroadcast).toHaveBeenCalledWith({ title: 'নতুন খবর', body: 'বিস্তারিত', target: 'all', committeeIds: [] }),
    );
    await waitFor(() => expect(screen.getByLabelText('শিরোনাম')).toHaveValue(''));
    expect(screen.getByLabelText('বার্তা')).toHaveValue('');
    await waitFor(() => expect(api.listBroadcasts.mock.calls.length).toBeGreaterThan(before));
    expect(await screen.findByText(/১২ জনকে পাঠানো হয়েছে/)).toBeInTheDocument();
  });

  it('preview shows app name, title and truncated body', async () => {
    const user = userEvent.setup();
    wrap();
    await user.type(screen.getByLabelText('শিরোনাম'), 'শিরোনাম১');
    await user.click(screen.getByLabelText('বার্তা'));
    await user.paste('x'.repeat(200));
    const prev = screen.getByTestId('phone-preview');
    expect(prev).toHaveTextContent('Draw Manager');
    expect(prev).toHaveTextContent('শিরোনাম১');
    expect(prev).toHaveTextContent('x'.repeat(178) + '…');
    expect(prev).not.toHaveTextContent('x'.repeat(179));
  });

  it('renders history rows and the empty state', async () => {
    api.listBroadcasts.mockResolvedValue({
      rows: [{ id: 'b1', title: 'পুরনো খবর', body: 'ব', target: 'managers', committee_count: 0, sent_count: 5, created_by_name: 'রাহী', sent_at: '2026-12-01T04:00:00Z' }],
      total: 1,
    });
    wrap();
    expect((await screen.findAllByText('পুরনো খবর')).length).toBeGreaterThan(0);
    expect(screen.getAllByText('শুধু ম্যানেজার').length).toBeGreaterThan(0);
  });

  it('shows an empty history', async () => {
    wrap();
    expect(await screen.findByText('এখনো কিছু পাঠানো হয়নি')).toBeInTheDocument();
  });
});
