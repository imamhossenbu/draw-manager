import { supabase } from '@/lib/supabase';

export interface AppConfig {
  latest_version: string;
  min_version: string;
  soft_update: boolean;
  maintenance: boolean;
  maintenance_message: string | null;
  maintenance_until: string | null;
  support_whatsapp: string | null;
  support_email: string | null;
  privacy_url: string | null;
  terms_url: string | null;
  updated_at: string;
  updated_by_name: string | null;
}

/** Everything the update RPC overwrites: always send every field. */
export type AppConfigInput = Omit<AppConfig, 'updated_at' | 'updated_by_name'>;

export const BAD_VERSION_MSG = 'ভার্সন ১.২.৩ ধাঁচে দিন';
export const MIN_ABOVE_LATEST_MSG = 'সর্বনিম্ন ভার্সন সর্বশেষের চেয়ে বড়';

const VERSION = /^\d+\.\d+\.\d+$/;
const parts = (v: string) => v.split('.').map(Number);

/** Same rules as the RPC (BAD_VERSION, MIN_ABOVE_LATEST); messages are for under the fields. */
export function validateVersions(latest: string, min: string): { latest?: string; min?: string } {
  const out: { latest?: string; min?: string } = {};
  if (!VERSION.test(latest)) out.latest = BAD_VERSION_MSG;
  if (!VERSION.test(min)) out.min = BAD_VERSION_MSG;
  if (!out.latest && !out.min) {
    const a = parts(latest);
    const b = parts(min);
    for (let i = 0; i < 3; i++) {
      if (b[i] !== a[i]) {
        if (b[i] > a[i]) out.min = MIN_ABOVE_LATEST_MSG;
        break;
      }
    }
  }
  return out;
}

export async function getAppConfig(): Promise<AppConfig> {
  const { data, error } = await supabase.rpc('admin_app_config');
  if (error) throw error;
  return data as AppConfig;
}

export async function updateAppConfig(c: AppConfigInput): Promise<void> {
  const { error } = await supabase.rpc('admin_update_app_config', {
    p_latest_version: c.latest_version,
    p_min_version: c.min_version,
    p_soft_update: c.soft_update,
    p_maintenance: c.maintenance,
    p_maintenance_message: c.maintenance_message,
    p_maintenance_until: c.maintenance_until,
    p_support_whatsapp: c.support_whatsapp,
    p_support_email: c.support_email,
    p_privacy_url: c.privacy_url,
    p_terms_url: c.terms_url,
  });
  if (error) throw error;
}
