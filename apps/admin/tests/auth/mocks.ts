import { vi } from 'vitest';

export const nav = {
  replace: vi.fn(),
  push: vi.fn(),
  pathname: '/',
  search: new URLSearchParams(),
};

export const mockSupabase = {
  auth: {
    signInWithPassword: vi.fn(),
    signOut: vi.fn(async () => ({ error: null })),
    getSession: vi.fn(),
    onAuthStateChange: vi.fn(() => ({ data: { subscription: { unsubscribe: vi.fn() } } })),
    updateUser: vi.fn(),
  },
  rpc: vi.fn(),
  from: vi.fn(),
};

export function profileRow(row: Record<string, unknown> | null) {
  mockSupabase.from.mockReturnValue({
    select: () => ({ eq: () => ({ maybeSingle: async () => ({ data: row, error: null }) }) }),
  });
}

export function resetMocks() {
  nav.replace.mockReset();
  nav.push.mockReset();
  nav.pathname = '/';
  nav.search = new URLSearchParams();
  mockSupabase.auth.signInWithPassword.mockReset();
  mockSupabase.auth.signOut.mockClear();
  mockSupabase.auth.getSession.mockReset();
  mockSupabase.auth.updateUser.mockReset();
  mockSupabase.rpc.mockReset();
  mockSupabase.from.mockReset();
}

export const ADMIN = {
  user_id: 'u1',
  name: 'রহিম',
  role: 'সাপোর্ট',
  is_super: false,
  permissions: ['committees.view'],
};
