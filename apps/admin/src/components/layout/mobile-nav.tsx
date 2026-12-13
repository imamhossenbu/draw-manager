'use client';

import { Drawer } from '@/components/ui';
import { NavLinks } from './sidebar';

/** Under 768px the sidebar is a drawer opened from the topbar hamburger. */
export function MobileNav({ open, onClose }: { open: boolean; onClose: () => void }) {
  return (
    <Drawer open={open} onClose={onClose} title="ড্র ম্যানেজার">
      <NavLinks labels="always" onNavigate={onClose} />
    </Drawer>
  );
}
