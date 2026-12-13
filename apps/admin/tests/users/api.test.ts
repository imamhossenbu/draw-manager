import { beforeEach, describe, expect, it, vi } from 'vitest';

const sb = vi.hoisted(() => ({ rpc: vi.fn(), functions: { invoke: vi.fn() } }));
vi.mock('@/lib/supabase', () => ({ supabase: sb }));

import { isAuthError } from '@/lib/errors';
import { listUsers, resetPassword } from '@/features/users/api';

beforeEach(() => {
  sb.rpc.mockReset();
  sb.functions.invoke.mockReset();
});

describe('users api', () => {
  it('maps tri-state filters to null/boolean and page to offset', async () => {
    sb.rpc.mockResolvedValue({ data: { rows: [], total: 0 }, error: null });
    await listUsers({ q: '', blocked: 'true', managers: 'false', deleting: '', page: 3 });
    expect(sb.rpc).toHaveBeenCalledWith('admin_list_users', {
      p_q: null, p_blocked: true, p_managers: false, p_deleting: null, p_limit: 25, p_offset: 50,
    });
  });

  it('resetPassword returns the password', async () => {
    sb.functions.invoke.mockResolvedValue({ data: { temp_password: 'pw' }, error: null });
    await expect(resetPassword('u1')).resolves.toBe('pw');
    expect(sb.functions.invoke).toHaveBeenCalledWith('admin-reset-password', { body: { user_id: 'u1' } });
  });

  it('resetPassword surfaces the hint from the error response body', async () => {
    const context = new Response(JSON.stringify({ error: 'ADMIN_TARGET' }), { status: 403 });
    sb.functions.invoke.mockResolvedValue({ data: null, error: { name: 'FunctionsHttpError', message: 'x', context } });
    await expect(resetPassword('u1')).rejects.toMatchObject({ hint: 'ADMIN_TARGET' });
  });

  it('resetPassword treats a 401 (expired JWT) as an auth error even without a hint', async () => {
    const context = new Response(JSON.stringify({ msg: 'Invalid JWT' }), { status: 401 });
    sb.functions.invoke.mockResolvedValue({ data: null, error: { name: 'FunctionsHttpError', message: 'x', context } });
    const e = await resetPassword('u1').catch((x) => x);
    expect(isAuthError(e)).toBe(true);
  });

  it('resetPassword on a network error keeps the original error', async () => {
    const err = { name: 'FunctionsFetchError', message: 'Failed to fetch' };
    sb.functions.invoke.mockResolvedValue({ data: null, error: err });
    await expect(resetPassword('u1')).rejects.toBe(err);
  });
});
