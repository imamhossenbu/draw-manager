import { beforeEach, describe, expect, it, vi } from 'vitest';
const sb = vi.hoisted(() => ({ rpc: vi.fn() }));
vi.mock('@/lib/supabase', () => ({ supabase: sb }));
import { addAdmin, deleteRole, removeAdmin, saveRole, updateAdmin } from '@/features/team/api';

beforeEach(() => sb.rpc.mockReset().mockResolvedValue({ data: null, error: null }));

describe('team api', () => {
  it('addAdmin sends the normalized phone', async () => {
    await addAdmin('০১৭১২-৩৪৫৬৭৮', 'r1');
    expect(sb.rpc).toHaveBeenCalledWith('admin_add_admin', { p_phone: '+8801712345678', p_role: 'r1' });
  });
  it('addAdmin rejects a bad phone without calling the server', async () => {
    await expect(addAdmin('123', 'r1')).rejects.toMatchObject({ hint: 'INVALID_PHONE' });
    expect(sb.rpc).not.toHaveBeenCalled();
  });
  it('updateAdmin passes null for unchanged', async () => {
    await updateAdmin('u1', 'r2', null);
    expect(sb.rpc).toHaveBeenCalledWith('admin_update_admin', { p_user: 'u1', p_role: 'r2', p_disabled: null });
  });
  it('removeAdmin / deleteRole', async () => {
    await removeAdmin('u1');
    expect(sb.rpc).toHaveBeenCalledWith('admin_remove_admin', { p_user: 'u1' });
    await deleteRole('r1');
    expect(sb.rpc).toHaveBeenCalledWith('admin_delete_role', { p_id: 'r1' });
  });
  it('saveRole null id creates', async () => {
    await saveRole({ name: 'ক', description: '', permissions: ['users.view'] });
    expect(sb.rpc).toHaveBeenCalledWith('admin_save_role', { p_id: null, p_name: 'ক', p_description: '', p_permissions: ['users.view'] });
  });
  it('throws the rpc error', async () => {
    sb.rpc.mockResolvedValue({ data: null, error: { hint: 'ROLE_IN_USE' } });
    await expect(deleteRole('r1')).rejects.toMatchObject({ hint: 'ROLE_IN_USE' });
  });
});
