import { beforeEach, describe, expect, it, vi } from 'vitest';
const sb = vi.hoisted(() => ({ rpc: vi.fn() }));
vi.mock('@/lib/supabase', () => ({ supabase: sb }));
import { listAudit } from '@/features/audit/api';

beforeEach(() => sb.rpc.mockReset());

describe('audit api', () => {
  it('maps filters and page to rpc params', async () => {
    sb.rpc.mockResolvedValue({ data: { rows: [], total: 0 }, error: null });
    await listAudit({ admin: '', action: 'user.block', from: '2026-12-01', to: '', page: 2 });
    expect(sb.rpc).toHaveBeenCalledWith('admin_list_audit', {
      p_admin: null, p_action: 'user.block', p_from: '2026-12-01', p_to: null, p_limit: 25, p_offset: 25,
    });
  });
});
