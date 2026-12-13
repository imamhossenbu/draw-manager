'use client';

import { usePathname } from 'next/navigation';
import { motion, useReducedMotion } from 'motion/react';
import { useState, type ReactNode } from 'react';
import { ToastViewport } from '@/components/ui';
import { PageTitleContext } from './page-header';
import { MobileNav } from './mobile-nav';
import { titleFor } from './nav-items';
import { Sidebar } from './sidebar';
import { Topbar } from './topbar';

export function AppShell({ children }: { children: ReactNode }) {
  const pathname = usePathname();
  const reduce = useReducedMotion();
  const [pageTitle, setPageTitle] = useState<string | null>(null);
  const [menu, setMenu] = useState(false);
  return (
    <PageTitleContext.Provider value={setPageTitle}>
      <Sidebar />
      <MobileNav open={menu} onClose={() => setMenu(false)} />
      <Topbar title={pageTitle ?? titleFor(pathname)} onMenu={() => setMenu(true)} />
      <main className="pt-[var(--topbar-h)] md:pl-[72px] lg:pl-[240px]">
        <motion.div
          key={pathname}
          initial={reduce ? false : { opacity: 0, y: 6 }}
          animate={{ opacity: 1, y: 0 }}
          transition={{ duration: reduce ? 0 : 0.18 }}
          className="mx-auto max-w-[1280px] p-4 md:p-6"
        >
          {children}
        </motion.div>
      </main>
      <ToastViewport />
    </PageTitleContext.Provider>
  );
}
