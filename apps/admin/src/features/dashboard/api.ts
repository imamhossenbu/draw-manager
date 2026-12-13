import { supabase } from '@/lib/supabase';

export interface DailyPoint {
  day: string; // yyyy-MM-dd
  users: number;
  committees: number;
}

export interface RecentDraw {
  committee_id: string;
  committee_name: string;
  number: number;
  winner_label: string | null;
  pot: number;
  drawn_at: string;
}

export interface Dashboard {
  committees_total: number;
  users_total: number;
  committees_running: number;
  draws_this_month: number;
  daily: DailyPoint[];
  recent_draws: RecentDraw[];
}

export interface AuditRow {
  id: string;
  admin_id: string | null;
  admin_name: string | null;
  action: string;
  target_type: string | null;
  target_id: string | null;
  target_label: string | null;
  detail: Record<string, unknown> | null;
  created_at: string;
}

export async function fetchDashboard(): Promise<Dashboard> {
  const { data, error } = await supabase.rpc('admin_dashboard');
  if (error) throw error;
  return data as Dashboard;
}

export async function fetchRecentAudit(): Promise<{ rows: AuditRow[]; total: number }> {
  const { data, error } = await supabase.rpc('admin_list_audit', {
    p_admin: null,
    p_action: null,
    p_from: null,
    p_to: null,
    p_limit: 10,
    p_offset: 0,
  });
  if (error) throw error;
  return data as { rows: AuditRow[]; total: number };
}
