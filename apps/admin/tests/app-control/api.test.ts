import { beforeEach, describe, expect, it, vi } from 'vitest';

const sb = vi.hoisted(() => ({ rpc: vi.fn() }));
vi.mock('@/lib/supabase', () => ({ supabase: sb }));

import { getAppConfig, updateAppConfig, validateVersions } from '@/features/app-control/api';

beforeEach(() => sb.rpc.mockReset());

describe('app control api', () => {
  it('getAppConfig calls admin_app_config', async () => {
    sb.rpc.mockResolvedValue({ data: { latest_version: '1.0.0' }, error: null });
    await expect(getAppConfig()).resolves.toMatchObject({ latest_version: '1.0.0' });
    expect(sb.rpc).toHaveBeenCalledWith('admin_app_config');
  });

  it('updateAppConfig maps every field', async () => {
    sb.rpc.mockResolvedValue({ data: null, error: null });
    await updateAppConfig({
      latest_version: '1.2.0', min_version: '1.0.0', soft_update: true, maintenance: false,
      maintenance_message: null, maintenance_until: null, support_whatsapp: '+880', support_email: null, privacy_url: null, terms_url: null,
    });
    expect(sb.rpc).toHaveBeenCalledWith('admin_update_app_config', {
      p_latest_version: '1.2.0', p_min_version: '1.0.0', p_soft_update: true, p_maintenance: false,
      p_maintenance_message: null, p_maintenance_until: null, p_support_whatsapp: '+880', p_support_email: null,
      p_privacy_url: null, p_terms_url: null,
    });
  });

  it('validateVersions compares numerically', () => {
    expect(validateVersions('1.9.0', '1.10.0')).toEqual({ min: 'সর্বনিম্ন ভার্সন সর্বশেষের চেয়ে বড়' });
    expect(validateVersions('1.10.0', '1.9.0')).toEqual({});
    expect(validateVersions('1.2', '1.0.0').latest).toBeTruthy();
    expect(validateVersions('1.0.0', 'x').min).toBeTruthy();
  });
});
