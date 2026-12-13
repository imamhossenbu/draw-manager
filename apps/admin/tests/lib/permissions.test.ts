import { describe, expect, it } from 'vitest';
import { PERMISSIONS } from '@/lib/permissions';

describe('permissions', () => {
  it('has 10 unique keys incl users.block', () => {
    expect(PERMISSIONS).toHaveLength(10);
    expect(new Set(PERMISSIONS.map((p) => p.key)).size).toBe(10);
    expect(PERMISSIONS.some((p) => p.key === 'users.block')).toBe(true);
  });
});
