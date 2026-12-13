import { supabase } from '@/lib/supabase';

export const PAGE_SIZE = 25;

export const STATUS_LABEL: Record<string, string> = { setup: 'প্রস্তুতি', running: 'চলমান', finished: 'শেষ' };
export const MODE_LABEL: Record<string, string> = { per_draw: 'প্রতি ড্র', daily: 'দৈনিক' };

export interface CommitteeFilters {
  q: string;
  status: string;
  mode: string;
  blocked: string; // '' | 'true' | 'false'
  page: number; // 1-based
}

export interface CommitteeRow {
  id: string;
  name: string;
  join_code: string;
  status: string;
  kisti_mode: string;
  is_blocked: boolean;
  manager_id: string | null;
  manager_name: string | null;
  manager_phone: string | null;
  members: number;
  shares: number;
  rounds_drawn: number;
  rounds_total: number;
  created_at: string;
}

export interface CommitteeInfo {
  id: string;
  name: string;
  join_code: string;
  status: string;
  kisti_mode: string;
  installment: number;
  draw_amount: number;
  cadence: string;
  cadence_value: number;
  unpaid_rule: string;
  is_blocked: boolean;
  created_at: string;
  started_at: string | null;
  manager_id: string | null;
  manager_name: string | null;
  manager_phone: string | null;
}

export interface MemberRow {
  id: string;
  user_id: string | null;
  display_name: string;
  phone: string | null;
  role: string;
  status: string;
  has_app: boolean;
  shares: { id: string; label: string }[];
}

export interface RoundRow {
  id: string;
  number: number;
  scheduled_date: string;
  status: string;
  pot: number | null;
  winner_label: string | null;
  drawn_at: string | null;
  payout_given_at: string | null;
  payout_method: string | null;
}

export interface CancelledRow {
  id: string;
  round_number: number;
  winner_label: string | null;
  drawn_at: string;
  cancelled_at: string | null;
  reason: string | null;
}

export interface ManagerCandidate {
  user_id: string;
  display_name: string;
  phone: string | null;
}

export interface CommitteeDetail {
  committee: CommitteeInfo;
  members: MemberRow[];
  rounds: RoundRow[];
  cancelled: CancelledRow[];
  manager_candidates: ManagerCandidate[];
}

export interface PaymentRow {
  share_id: string;
  label: string;
  member_name: string;
  paid: boolean;
  amount: number | null;
  paid_on: string | null;
  method: string | null;
  days_paid: number | null;
  days_total: number | null;
}

export interface Payments {
  mode: string;
  period_from: string | null;
  period_to: string | null;
  rows: PaymentRow[];
}

export interface ActivityRow {
  id: string;
  actor_name: string | null;
  table_name: string;
  action: string;
  old_data: Record<string, unknown> | null;
  new_data: Record<string, unknown> | null;
  created_at: string;
}

export async function listCommittees(f: CommitteeFilters): Promise<{ rows: CommitteeRow[]; total: number }> {
  const { data, error } = await supabase.rpc('admin_list_committees', {
    p_q: f.q || null,
    p_status: f.status || null,
    p_mode: f.mode || null,
    p_blocked: f.blocked === '' ? null : f.blocked === 'true',
    p_limit: PAGE_SIZE,
    p_offset: (Math.max(1, f.page) - 1) * PAGE_SIZE,
  });
  if (error) throw error;
  return data as { rows: CommitteeRow[]; total: number };
}

export async function getCommittee(id: string): Promise<CommitteeDetail> {
  const { data, error } = await supabase.rpc('admin_committee', { p_id: id });
  if (error) throw error;
  return data as CommitteeDetail;
}

export async function getPayments(id: string, roundId: string): Promise<Payments> {
  const { data, error } = await supabase.rpc('admin_committee_payments', { p_id: id, p_round: roundId });
  if (error) throw error;
  return data as Payments;
}

export async function getActivity(id: string): Promise<ActivityRow[]> {
  const { data, error } = await supabase.rpc('admin_committee_activity', { p_id: id, p_limit: 50 });
  if (error) throw error;
  return data as ActivityRow[];
}

export async function setCommitteeBlocked(id: string, blocked: boolean): Promise<void> {
  const { error } = await supabase.rpc('admin_block_committee', { p_committee_id: id, p_blocked: blocked });
  if (error) throw error;
}

export async function changeManager(id: string, userId: string): Promise<void> {
  const { error } = await supabase.rpc('admin_change_manager', { p_committee_id: id, p_new_manager: userId });
  if (error) throw error;
}
