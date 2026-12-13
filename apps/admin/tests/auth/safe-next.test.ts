import { describe, expect, it } from 'vitest';
import { loginUrl, safeNext } from '@/features/auth/redirect';

describe('safeNext', () => {
  it('accepts same-app relative paths', () => {
    expect(safeNext('/users/?id=1')).toBe('/users/?id=1');
    expect(safeNext('/')).toBe('/');
  });
  it('rejects open-redirect shapes', () => {
    for (const bad of ['//evil.com', 'https://evil.com', '/\\evil.com', 'evil', '', null, undefined, '/login', '/login/?next=/x']) {
      expect(safeNext(bad as string | null | undefined)).toBe('/');
    }
  });
});

describe('loginUrl', () => {
  it('encodes the current path', () => {
    expect(loginUrl('/users/')).toBe('/login?next=%2Fusers%2F');
    expect(loginUrl('/')).toBe('/login');
  });
});
