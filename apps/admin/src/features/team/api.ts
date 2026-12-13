import { supabase } from '@/lib/supabase';
import { normalizePhone } from '@/lib/phone';
import type { PermissionKey } from '@/lib/permissions';

export interface TeamMember {
  user_id: string;
  full_name: string;
  phone: string | null;
  role_id: string;
  role_name: string;
  is_super: boolean;
  disabled_at: string | null;
  invited_by_name: string | null;
  created_at: string;
}

export interface Role {
  id: string;
  name: string;
  description: string | null;
  is_locked: boolean;
  permissions: PermissionKey[];
  admin_count: number;
}

async function call<T = void>(fn: string, args?: Record<string, unknown>): Promise<T> {
  const { data, error } = await supabase.rpc(fn, args);
  if (error) throw error;
  return data as T;
}

export const listTeam = () => call<TeamMember[]>('admin_list_team');
export const listRoles = () => call<Role[]>('admin_list_roles');

export async function addAdmin(phone: string, roleId: string): Promise<void> {
  const p = normalizePhone(phone);
  if (!p) throw { hint: 'INVALID_PHONE', message: 'invalid phone' };
  await call('admin_add_admin', { p_phone: p, p_role: roleId });
}

/** null = leave unchanged. */
export const updateAdmin = (userId: string, roleId: string | null, disabled: boolean | null) =>
  call('admin_update_admin', { p_user: userId, p_role: roleId, p_disabled: disabled });

export const removeAdmin = (userId: string) => call('admin_remove_admin', { p_user: userId });

export const saveRole = (r: { id?: string; name: string; description: string; permissions: PermissionKey[] }) =>
  call('admin_save_role', { p_id: r.id ?? null, p_name: r.name, p_description: r.description, p_permissions: r.permissions });

export const deleteRole = (id: string) => call('admin_delete_role', { p_id: id });
