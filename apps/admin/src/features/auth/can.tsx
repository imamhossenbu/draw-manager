'use client';

import type { ReactNode } from 'react';
import { ShieldOff } from 'lucide-react';
import { EmptyState } from '@/components/ui';
import type { PermissionKey } from '@/lib/permissions';
import { useAdmin } from './use-admin';

export function useCan(perm: PermissionKey): boolean {
  const { admin } = useAdmin();
  return Boolean(admin?.permissions.includes(perm));
}

/** Hides its children (a button, a section) without the permission. The server still enforces it. */
export function Can({ perm, children }: { perm: PermissionKey; children: ReactNode }) {
  return useCan(perm) ? <>{children}</> : null;
}

/** Page wrapper: shows the no-access state when the URL is opened directly. */
export function RequirePerm({ perm, children }: { perm: PermissionKey; children: ReactNode }) {
  if (!useCan(perm)) {
    return <EmptyState icon={ShieldOff} title="এই পেজ দেখার অনুমতি নেই" body="দরকার হলে সুপার অ্যাডমিনকে বলুন।" />;
  }
  return <>{children}</>;
}
