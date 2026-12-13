import { supabase } from '@/lib/supabase';

export const PAGE_SIZE = 25;
export const TITLE_MAX = 120;
export const BODY_MAX = 1000;
const PUSH_BODY_MAX = 178;

export type Target = 'all' | 'managers' | 'committees';

export const TARGET_LABEL: Record<Target, string> = {
  all: 'সবাই',
  managers: 'শুধু ম্যানেজার',
  committees: 'বাছাই করা কমিটি',
};

export interface CommitteeOption {
  id: string;
  name: string;
  join_code: string;
}

export interface BroadcastRow {
  id: string;
  title: string;
  body: string;
  target: Target;
  committee_count: number;
  sent_count: number;
  created_by_name: string | null;
  sent_at: string;
}

export interface SendInput {
  title: string;
  body: string;
  target: Target;
  committeeIds: string[];
}

/** The push shows the body cut at 178 characters, then an ellipsis. */
export function pushBody(body: string): string {
  return body.length > PUSH_BODY_MAX ? `${body.slice(0, PUSH_BODY_MAX)}…` : body;
}

export async function audience(target: Target, ids: string[]): Promise<number> {
  const { data, error } = await supabase.rpc('admin_broadcast_audience', {
    p_target: target,
    p_committee_ids: target === 'committees' ? ids : null,
  });
  if (error) throw error;
  return data as number;
}

export async function pickCommittees(q: string): Promise<CommitteeOption[]> {
  const { data, error } = await supabase.rpc('admin_pick_committees', { p_q: q });
  if (error) throw error;
  return data as CommitteeOption[];
}

export async function sendBroadcast(i: SendInput): Promise<{ id: string; sent_count: number }> {
  const { data, error } = await supabase.rpc('admin_send_broadcast', {
    p_title: i.title,
    p_body: i.body,
    p_target: i.target,
    p_committee_ids: i.target === 'committees' ? i.committeeIds : null,
  });
  if (error) throw error;
  return data as { id: string; sent_count: number };
}

export async function listBroadcasts(page: number): Promise<{ rows: BroadcastRow[]; total: number }> {
  const { data, error } = await supabase.rpc('admin_list_broadcasts', {
    p_limit: PAGE_SIZE,
    p_offset: (Math.max(1, page) - 1) * PAGE_SIZE,
  });
  if (error) throw error;
  return data as { rows: BroadcastRow[]; total: number };
}
