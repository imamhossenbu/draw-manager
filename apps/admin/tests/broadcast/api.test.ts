import { beforeEach, describe, expect, it, vi } from 'vitest';

const sb = vi.hoisted(() => ({ rpc: vi.fn() }));
vi.mock('@/lib/supabase', () => ({ supabase: sb }));

import { audience, listBroadcasts, pickCommittees, pushBody, sendBroadcast } from '@/features/broadcast/api';

beforeEach(() => sb.rpc.mockReset());

describe('broadcast api', () => {
  it('audience sends ids only for the committees target', async () => {
    sb.rpc.mockResolvedValue({ data: 7, error: null });
    await expect(audience('committees', ['a', 'b'])).resolves.toBe(7);
    expect(sb.rpc).toHaveBeenCalledWith('admin_broadcast_audience', { p_target: 'committees', p_committee_ids: ['a', 'b'] });
    await audience('all', ['a']);
    expect(sb.rpc).toHaveBeenLastCalledWith('admin_broadcast_audience', { p_target: 'all', p_committee_ids: null });
  });

  it('pickCommittees, sendBroadcast and listBroadcasts map their arguments', async () => {
    sb.rpc.mockResolvedValue({ data: [], error: null });
    await pickCommittees('বন্ধু');
    expect(sb.rpc).toHaveBeenLastCalledWith('admin_pick_committees', { p_q: 'বন্ধু' });
    sb.rpc.mockResolvedValue({ data: { id: 'x', sent_count: 3 }, error: null });
    await sendBroadcast({ title: 't', body: 'b', target: 'committees', committeeIds: ['a'] });
    expect(sb.rpc).toHaveBeenLastCalledWith('admin_send_broadcast', {
      p_title: 't', p_body: 'b', p_target: 'committees', p_committee_ids: ['a'],
    });
    sb.rpc.mockResolvedValue({ data: { rows: [], total: 0 }, error: null });
    await listBroadcasts(3);
    expect(sb.rpc).toHaveBeenLastCalledWith('admin_list_broadcasts', { p_limit: 25, p_offset: 50 });
  });

  it('throws the rpc error', async () => {
    sb.rpc.mockResolvedValue({ data: null, error: { hint: 'NO_AUDIENCE', message: 'x' } });
    await expect(sendBroadcast({ title: 't', body: 'b', target: 'all', committeeIds: [] })).rejects.toMatchObject({ hint: 'NO_AUDIENCE' });
  });

  it('pushBody truncates like the push', () => {
    expect(pushBody('a'.repeat(178))).toBe('a'.repeat(178));
    expect(pushBody('a'.repeat(179))).toBe('a'.repeat(178) + '…');
  });
});
