'use client';

import Link from 'next/link';
import { usePathname } from 'next/navigation';
import { useAdmin } from '@/features/auth/use-admin';
import { cn } from '@/components/ui/cn';
import { isActive, NAV_ITEMS } from './nav-items';

/** Nav links the admin may use. `labels="responsive"` hides text at 768–1023px (icon-only rail). */
export function NavLinks({ labels, onNavigate }: { labels: 'responsive' | 'always'; onNavigate?: () => void }) {
  const pathname = usePathname();
  const { admin } = useAdmin();
  const items = NAV_ITEMS.filter((i) => !i.perm || admin?.permissions.includes(i.perm));
  return (
    <nav aria-label="প্রধান মেনু" className="flex flex-col gap-1 p-3">
      {items.map(({ href, label, icon: Icon }) => {
        const active = isActive(href, pathname);
        return (
          <Link
            key={href}
            href={href}
            onClick={onNavigate}
            title={label}
            aria-label={labels === 'responsive' ? label : undefined}
            aria-current={active ? 'page' : undefined}
            className={cn(
              'flex h-11 items-center gap-3 rounded-lg px-3 text-[15px] font-medium transition-colors duration-150 outline-none focus-visible:ring-2 focus-visible:ring-teal/40',
              labels === 'responsive' && 'justify-center lg:justify-start',
              active ? 'bg-band text-teal-dark' : 'text-muted hover:bg-bg hover:text-ink',
            )}
          >
            <Icon className="size-5 shrink-0" aria-hidden strokeWidth={1.9} />
            <span className={cn(labels === 'responsive' && 'hidden lg:inline')}>{label}</span>
          </Link>
        );
      })}
    </nav>
  );
}

export function Sidebar() {
  return (
    <aside className="fixed inset-y-0 left-0 z-30 hidden w-[72px] flex-col border-r border-line bg-white md:flex lg:w-[240px]">
      <div className="flex h-[var(--topbar-h)] items-center justify-center gap-2 border-b border-line px-4 lg:justify-start">
        <span className="grid size-8 shrink-0 place-items-center rounded-lg bg-teal text-sm font-bold text-white">ড্র</span>
        <span className="hidden text-[15px] font-semibold text-ink lg:inline">ড্র ম্যানেজার</span>
      </div>
      <div className="min-h-0 flex-1 overflow-y-auto">
        <NavLinks labels="responsive" />
      </div>
    </aside>
  );
}
