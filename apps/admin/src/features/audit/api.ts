import { supabase } from '@/lib/supabase';
import type { AuditRow } from '@/features/dashboard/api';

export type { AuditRow };
export const PAGE_SIZE = 25;

export interface AuditFilters {
  admin: string;
  action: string;
  /** 'yyyy-MM-dd' (Dhaka) or ''. */
  from: string;
  to: string;
  page: number; // 1-based
}

export async function listAudit(f: AuditFilters): Promise<{ rows: AuditRow[]; total: number }> {
  const { data, error } = await supabase.rpc('admin_list_audit', {
    p_admin: f.admin || null,
    p_action: f.action || null,
    p_from: f.from || null,
    p_to: f.to || null,
    p_limit: PAGE_SIZE,
    p_offset: (Math.max(1, f.page) - 1) * PAGE_SIZE,
  });
  if (error) throw error;
  return data as { rows: AuditRow[]; total: number };
}

export async function listAuditAdmins(): Promise<{ id: string; name: string }[]> {
  const { data, error } = await supabase.rpc('admin_audit_admins');
  if (error) throw error;
  return data as { id: string; name: string }[];
}
