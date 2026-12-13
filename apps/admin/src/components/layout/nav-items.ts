import {
  LayoutDashboard,
  Landmark,
  Megaphone,
  ScrollText,
  ShieldCheck,
  SlidersHorizontal,
  Users,
  type LucideIcon,
} from 'lucide-react';
import type { PermissionKey } from '@/lib/permissions';

export type NavItem = { href: string; label: string; icon: LucideIcon; perm?: PermissionKey };

export const NAV_ITEMS: NavItem[] = [
  { href: '/', label: 'ড্যাশবোর্ড', icon: LayoutDashboard },
  { href: '/committees', label: 'কমিটি', icon: Landmark, perm: 'committees.view' },
  { href: '/users', label: 'ইউজার', icon: Users, perm: 'users.view' },
  { href: '/broadcast', label: 'Notification পাঠান', icon: Megaphone, perm: 'broadcast' },
  { href: '/app-control', label: 'অ্যাপ কন্ট্রোল', icon: SlidersHorizontal, perm: 'app_control' },
  { href: '/audit', label: 'অডিট লগ', icon: ScrollText, perm: 'audit.view' },
  { href: '/team', label: 'টিম', icon: ShieldCheck, perm: 'admins.manage' },
];

const trim = (p: string) => (p.length > 1 ? p.replace(/\/+$/, '') : p);

export function isActive(href: string, pathname: string): boolean {
  const path = trim(pathname);
  return href === '/' ? path === '/' : path === href || path.startsWith(`${href}/`);
}

export function titleFor(pathname: string): string {
  if (trim(pathname) === '/account') return 'আমার অ্যাকাউন্ট';
  return NAV_ITEMS.find((i) => isActive(i.href, pathname))?.label ?? '';
}
