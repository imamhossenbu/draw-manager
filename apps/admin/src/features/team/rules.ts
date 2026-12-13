import type { Admin } from '@/features/auth/use-admin';
import type { Role, TeamMember } from './api';

/**
 * Mirrors the server rule (_role_exceeds_caller) so the UI never offers an action that always fails:
 * a non-super caller cannot hand out, edit or remove anything above their own permissions.
 */
export function roleExceeds(admin: Admin, role: Role | undefined): boolean {
  if (admin.is_super) return false;
  if (!role) return true;
  return role.is_locked || !role.permissions.every((p) => admin.permissions.includes(p));
}

/** Roles the caller may assign. */
export const assignableRoles = (admin: Admin, roles: Role[]) => roles.filter((r) => !roleExceeds(admin, r));

export function canActOnMember(admin: Admin, m: TeamMember, roles: Role[]): boolean {
  if (m.user_id === admin.user_id) return false;
  if (admin.is_super) return true;
  if (m.is_super) return false;
  return !roleExceeds(admin, roles.find((r) => r.id === m.role_id));
}

export function canEditRole(admin: Admin, role: Role, myRoleId: string | undefined): boolean {
  if (role.is_locked) return false;
  if (admin.is_super) return role.id !== myRoleId;
  return !roleExceeds(admin, role) && role.id !== myRoleId;
}

export const canDeleteRole = (admin: Admin, role: Role, myRoleId: string | undefined) =>
  !role.is_locked && role.id !== myRoleId && !roleExceeds(admin, role);
