import type { ReactNode } from 'react';
import { AdminGate } from '@/features/auth/admin-gate';
import { AppShell } from '@/components/layout/app-shell';

export default function PanelLayout({ children }: { children: ReactNode }) {
  return (
    <AdminGate>
      <AppShell>{children}</AppShell>
    </AdminGate>
  );
}
