import { describe, expect, it } from 'vitest';
import { render, screen } from '@testing-library/react';
import { AdminContext } from '@/features/auth/use-admin';
import { Can, RequirePerm } from '@/features/auth/can';

const admin = { user_id: 'u', name: 'ক', role: 'r', is_super: false, permissions: ['users.view' as const] };
const wrap = (ui: React.ReactNode) =>
  render(<AdminContext.Provider value={{ admin, loading: false }}>{ui}</AdminContext.Provider>);

describe('permissions', () => {
  it('Can renders only with the permission', () => {
    wrap(<><Can perm="users.view">yes</Can><Can perm="users.block">no</Can></>);
    expect(screen.getByText('yes')).toBeInTheDocument();
    expect(screen.queryByText('no')).toBeNull();
  });
  it('RequirePerm shows the no-access state', () => {
    wrap(<RequirePerm perm="admins.manage">secret</RequirePerm>);
    expect(screen.getByText('এই পেজ দেখার অনুমতি নেই')).toBeInTheDocument();
    expect(screen.queryByText('secret')).toBeNull();
  });
});
