import { describe, expect, it } from 'vitest';
import { friendlyError, isAuthError } from '@/lib/errors';

describe('errors', () => {
  it('maps hints', () => {
    expect(friendlyError({ hint: 'ADMIN_TARGET' })).toContain('অ্যাডমিন');
    expect(friendlyError({ hint: 'NOT_AUTH' })).toBe('আবার লগইন করুন');
  });
  it('network and unknown', () => {
    expect(friendlyError(new TypeError('Failed to fetch'))).toBe('ইন্টারনেট সংযোগ দেখুন');
    expect(friendlyError({ message: 'weird' })).toBe('কিছু একটা ভুল হয়েছে, আবার চেষ্টা করুন');
    expect(friendlyError(null)).toBe('কিছু একটা ভুল হয়েছে, আবার চেষ্টা করুন');
  });
  it('TARGET_BLOCKED is a plain error with its own message, never an auth error', () => {
    expect(friendlyError({ hint: 'TARGET_BLOCKED' })).toBe('এই ইউজার ব্লক করা আছে');
    expect(isAuthError({ hint: 'TARGET_BLOCKED' })).toBe(false);
  });
  it('isAuthError', () => {
    expect(isAuthError({ hint: 'NOT_AUTH' })).toBe(true);
    expect(isAuthError({ hint: 'USER_BLOCKED' })).toBe(true);
    expect(isAuthError({ hint: 'NOT_ADMIN' })).toBe(true);
    expect(isAuthError({ message: 'JWT expired' })).toBe(true);
    expect(isAuthError({ hint: 'NO_PERMISSION' })).toBe(false);
  });
});

describe('avatar errors', () => {
  it('INVALID_AVATAR has a Bangla message', () => {
    expect(friendlyError({ hint: 'INVALID_AVATAR', message: 'x' })).toBe('ছবি সেভ হয়নি, আবার চেষ্টা করুন');
  });
});
