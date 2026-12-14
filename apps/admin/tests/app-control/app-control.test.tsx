import { beforeEach, describe, expect, it, vi } from 'vitest';
import { act, render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { AdminContext } from '@/features/auth/use-admin';

const api = vi.hoisted(() => ({ getAppConfig: vi.fn(), updateAppConfig: vi.fn() }));
vi.mock('@/features/app-control/api', async () => ({
  ...(await vi.importActual<typeof import('@/features/app-control/api')>('@/features/app-control/api')),
  ...api,
}));

import { AppControlPage } from '@/features/app-control/app-control-page';
import { UntilPicker } from '@/features/app-control/until-picker';

const cfg = (over = {}) => ({
  id: 1, latest_version: '1.9.0', min_version: '1.0.0', soft_update: true, maintenance: false,
  maintenance_message: 'কাজ চলছে', maintenance_until: '2026-12-20T04:30:00+00:00',
  feature_flags: {}, privacy_url: 'https://p.example', terms_url: null,
  support_whatsapp: '+8801700000000', support_email: 'a@b.c', updated_by: 'u', updated_at: '2026-12-10T05:00:00Z',
  updated_by_name: 'রাহী', ...over,
});

function wrap() {
  const admin = { user_id: 'me', name: 'ক', role: 'r', is_super: false, permissions: ['app_control'] as never };
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  const r = render(
    <QueryClientProvider client={qc}>
      <AdminContext.Provider value={{ admin, loading: false }}>
        <AppControlPage />
      </AdminContext.Provider>
    </QueryClientProvider>,
  );
  return { ...r, qc };
}

beforeEach(() => {
  api.getAppConfig.mockReset().mockResolvedValue(cfg());
  api.updateAppConfig.mockReset().mockResolvedValue(undefined);
});

const save = () => screen.getByRole('button', { name: 'সেভ করুন' });

describe('app control form', () => {
  it('save is disabled until something changes; shows who changed last', async () => {
    const user = userEvent.setup();
    wrap();
    await screen.findByLabelText('সর্বশেষ ভার্সন');
    expect(screen.getByText(/শেষ বদল: রাহী,/)).toBeInTheDocument();
    expect(save()).toBeDisabled();
    await user.type(screen.getByLabelText('সর্বশেষ ভার্সন'), '1');
    expect(save()).toBeEnabled();
  });

  it('min above latest shows the message and does not call the rpc', async () => {
    const user = userEvent.setup();
    wrap();
    const min = await screen.findByLabelText('সর্বনিম্ন ভার্সন');
    await user.clear(min);
    await user.type(min, '1.10.0');
    expect(screen.getByText('সর্বনিম্ন ভার্সন সর্বশেষের চেয়ে বড়')).toBeInTheDocument();
    await user.click(save());
    expect(api.updateAppConfig).not.toHaveBeenCalled();
  });

  it('bad version format shows a message', async () => {
    const user = userEvent.setup();
    wrap();
    const latest = await screen.findByLabelText('সর্বশেষ ভার্সন');
    await user.clear(latest);
    await user.type(latest, '1.2');
    expect(screen.getByText('ভার্সন ১.২.৩ ধাঁচে দিন')).toBeInTheDocument();
    await user.click(save());
    expect(api.updateAppConfig).not.toHaveBeenCalled();
  });

  it('a version typed in Bangla digits is accepted and saved in ASCII digits', async () => {
    const user = userEvent.setup();
    wrap();
    const latest = await screen.findByLabelText('সর্বশেষ ভার্সন');
    await user.clear(latest);
    await user.type(latest, '২.০.১');
    expect(screen.queryByText('ভার্সন ১.২.৩ ধাঁচে দিন')).not.toBeInTheDocument();
    await user.click(save());
    await waitFor(() => expect(api.updateAppConfig).toHaveBeenCalled());
    expect(api.updateAppConfig.mock.calls[0][0]).toMatchObject({ latest_version: '2.0.1' });
  });

  it('every text field shows a placeholder', async () => {
    wrap();
    await screen.findByLabelText('সর্বশেষ ভার্সন');
    for (const label of ['সর্বশেষ ভার্সন', 'সর্বনিম্ন ভার্সন', 'ইউজারকে বার্তা', 'সাপোর্ট হোয়াটসঅ্যাপ', 'সাপোর্ট ইমেইল', 'প্রাইভেসি পলিসি লিংক', 'শর্তাবলী লিংক']) {
      expect(screen.getByLabelText(label).getAttribute('placeholder'), label).toBeTruthy();
    }
  });

  it('changing one field still sends every other loaded value unchanged; empty becomes null', async () => {
    const user = userEvent.setup();
    wrap();
    const email = await screen.findByLabelText('সাপোর্ট ইমেইল');
    await user.clear(email);
    await user.click(save());
    await waitFor(() => expect(api.updateAppConfig).toHaveBeenCalledTimes(1));
    expect(api.updateAppConfig).toHaveBeenCalledWith({
      latest_version: '1.9.0', min_version: '1.0.0', soft_update: true, maintenance: false,
      maintenance_message: 'কাজ চলছে', maintenance_until: '2026-12-20T04:30:00+00:00',
      support_whatsapp: '+8801700000000', support_email: null, privacy_url: 'https://p.example', terms_url: null,
    });
  });

  it('turning maintenance on asks for confirmation first', async () => {
    const user = userEvent.setup();
    wrap();
    await user.click(await screen.findByRole('switch', { name: 'মেইনটেন্যান্স মোড' }));
    await user.click(save());
    const dlg = await screen.findByRole('alertdialog');
    expect(dlg).toHaveTextContent('সব ইউজার অ্যাপ ব্যবহার করতে পারবে না');
    expect(api.updateAppConfig).not.toHaveBeenCalled();
    await user.click(screen.getByRole('button', { name: 'চালু করুন' }));
    await waitFor(() => expect(api.updateAppConfig).toHaveBeenCalledWith(expect.objectContaining({ maintenance: true })));
  });
});

describe('concurrent edits', () => {
  const newer = cfg({ latest_version: '2.0.0', updated_at: '2026-12-13T05:00:00Z', updated_by_name: 'করিম' });

  it('dirty form keeps edits and shows a notice; the button loads the new values', async () => {
    const user = userEvent.setup();
    const { qc } = wrap();
    const email = await screen.findByLabelText('সাপোর্ট ইমেইল');
    await user.type(email, 'x');
    act(() => qc.setQueryData(['app-config'], newer));
    expect(await screen.findByText('অন্য একজন অ্যাডমিন এইমাত্র সেটিংস বদলেছেন')).toBeInTheDocument();
    expect(screen.getByLabelText('সাপোর্ট ইমেইল')).toHaveValue('a@b.cx');
    expect(screen.getByLabelText('সর্বশেষ ভার্সন')).toHaveValue('1.9.0');
    await user.click(screen.getByRole('button', { name: 'নতুনটা দেখুন' }));
    expect(screen.getByLabelText('সাপোর্ট ইমেইল')).toHaveValue('a@b.c');
    expect(screen.getByLabelText('সর্বশেষ ভার্সন')).toHaveValue('2.0.0');
    expect(screen.queryByText('অন্য একজন অ্যাডমিন এইমাত্র সেটিংস বদলেছেন')).not.toBeInTheDocument();
  });

  it('clean form adopts the new server values', async () => {
    const { qc } = wrap();
    await screen.findByLabelText('সর্বশেষ ভার্সন');
    act(() => qc.setQueryData(['app-config'], newer));
    await waitFor(() => expect(screen.getByLabelText('সর্বশেষ ভার্সন')).toHaveValue('2.0.0'));
    expect(screen.queryByText('অন্য একজন অ্যাডমিন এইমাত্র সেটিংস বদলেছেন')).not.toBeInTheDocument();
    expect(save()).toBeDisabled();
  });

  it('after its own save the form resets to the saved values with save disabled', async () => {
    const user = userEvent.setup();
    wrap();
    const latest = await screen.findByLabelText('সর্বশেষ ভার্সন');
    api.getAppConfig.mockResolvedValue(cfg({ latest_version: '1.9.1', updated_at: '2026-12-13T06:00:00Z' }));
    await user.clear(latest);
    await user.type(latest, '1.9.1');
    await user.click(save());
    await waitFor(() => expect(api.updateAppConfig).toHaveBeenCalledTimes(1));
    await waitFor(() => expect(save()).toBeDisabled());
    expect(screen.getByLabelText('সর্বশেষ ভার্সন')).toHaveValue('1.9.1');
  });
});

describe('until picker', () => {
  it('shows Dhaka time, edits the hour and clears', async () => {
    const onChange = vi.fn();
    const user = userEvent.setup();
    render(<UntilPicker value="2026-12-20T04:30:00+00:00" onChange={onChange} />);
    // 04:30 UTC = 10:30 Dhaka
    expect(screen.getByRole('combobox', { name: 'ঘণ্টা' })).toHaveTextContent('১০');
    await user.click(screen.getByRole('combobox', { name: 'ঘণ্টা' }));
    await user.click(screen.getByRole('option', { name: '১১' }));
    expect(onChange).toHaveBeenLastCalledWith(new Date('2026-12-20T11:30:00+06:00').toISOString());
    await user.click(screen.getByRole('button', { name: 'মুছুন' }));
    expect(onChange).toHaveBeenLastCalledWith(null);
  });

  it('empty value offers to set a time', async () => {
    const onChange = vi.fn();
    const user = userEvent.setup();
    render(<UntilPicker value={null} onChange={onChange} />);
    await user.click(screen.getByRole('button', { name: 'সময় ঠিক করুন' }));
    expect(onChange).toHaveBeenCalledWith(expect.stringMatching(/^\d{4}-\d{2}-\d{2}T/));
  });
});
