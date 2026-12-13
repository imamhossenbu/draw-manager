import { supabase } from '@/lib/supabase';

export const PAGE_SIZE = 25;

export interface UserFilters {
  q: string;
  blocked: string; // '' | 'true' | 'false'
  managers: string;
  deleting: string;
  page: number; // 1-based
}

export interface UserRow {
  id: string;
  full_name: string;
  phone: string | null;
  email: string | null;
  email_verified: boolean;
  avatar_url: string | null;
  is_blocked: boolean;
  is_admin: boolean;
  committees: number;
  managing: number;
  deletion_requested: boolean;
  created_at: string;
}

export interface UserDetail {
  profile: {
    id: string;
    full_name: string;
    phone: string | null;
    email: string | null;
    email_verified: boolean;
    avatar_url: string | null;
    is_blocked: boolean;
    must_change_password: boolean;
    created_at: string;
  };
  admin: { role_name: string; is_super: boolean; disabled_at: string | null } | null;
  committees: {
    committee_id: string;
    name: string;
    status: string;
    role: string;
    member_status: string;
    shares: number;
  }[];
  managed_active: { id: string; name: string }[];
  last_seen: string | null;
  app_version: string | null;
  deletion: { requested_at: string; purge_after: string } | null;
}

const tri = (v: string) => (v === '' ? null : v === 'true');

export async function listUsers(f: UserFilters): Promise<{ rows: UserRow[]; total: number }> {
  const { data, error } = await supabase.rpc('admin_list_users', {
    p_q: f.q || null,
    p_blocked: tri(f.blocked),
    p_managers: tri(f.managers),
    p_deleting: tri(f.deleting),
    p_limit: PAGE_SIZE,
    p_offset: (Math.max(1, f.page) - 1) * PAGE_SIZE,
  });
  if (error) throw error;
  return data as { rows: UserRow[]; total: number };
}

export async function getUser(id: string): Promise<UserDetail> {
  const { data, error } = await supabase.rpc('admin_user', { p_id: id });
  if (error) throw error;
  return data as UserDetail;
}

export async function setUserBlocked(id: string, blocked: boolean): Promise<void> {
  const { error } = await supabase.rpc('admin_set_user_blocked', { p_user: id, p_blocked: blocked });
  if (error) throw error;
}

export async function logoutEverywhere(id: string): Promise<void> {
  const { error } = await supabase.rpc('admin_logout_everywhere', { p_user: id });
  if (error) throw error;
}

/** The returned password must only ever live in component state: never cached, logged or put in a URL. */
export async function resetPassword(id: string): Promise<string> {
  const { data, error } = await supabase.functions.invoke('admin-reset-password', { body: { user_id: id } });
  if (error) {
    const ctx = (error as { context?: unknown }).context;
    if (ctx instanceof Response) {
      // an expired JWT is rejected before our code runs, so there may be no hint in the body
      if (ctx.status === 401) throw { hint: 'NOT_AUTH', message: 'unauthenticated' };
      try {
        const body = (await ctx.json()) as { error?: unknown };
        if (typeof body.error === 'string') throw { hint: body.error, message: body.error };
      } catch (e) {
        if (e && typeof e === 'object' && 'hint' in e) throw e;
      }
    }
    throw error;
  }
  const pw = (data as { temp_password?: unknown } | null)?.temp_password;
  if (typeof pw !== 'string' || !pw) throw new Error('empty response');
  return pw;
}
