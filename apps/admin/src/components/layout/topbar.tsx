'use client';

import Link from 'next/link';
import { useRouter } from 'next/navigation';
import { useEffect, useRef, useState } from 'react';
import { useQueryClient } from '@tanstack/react-query';
import { ChevronDown, LogOut, Menu, UserRound } from 'lucide-react';
import { useMyProfile } from '@/features/account/use-my-profile';
import { useAdmin } from '@/features/auth/use-admin';
import { Avatar } from '@/features/users/avatar';
import { logout } from '@/features/auth/redirect';

export function Topbar({ title, onMenu }: { title: string; onMenu: () => void }) {
  return (
    <header className="fixed top-0 right-0 left-0 z-20 flex h-[var(--topbar-h)] items-center gap-2 border-b border-line bg-white/95 px-3 backdrop-blur md:left-[72px] md:px-6 lg:left-[240px]">
      <button
        type="button"
        onClick={onMenu}
        aria-label="মেনু খুলুন"
        className="grid size-11 place-items-center rounded-lg text-muted hover:bg-bg hover:text-ink md:hidden"
      >
        <Menu className="size-5" aria-hidden />
      </button>
      <p className="min-w-0 flex-1 truncate text-[15px] font-semibold text-ink">{title}</p>
      <UserMenu />
    </header>
  );
}

function UserMenu() {
  const { admin } = useAdmin();
  const profile = useMyProfile();
  const router = useRouter();
  const qc = useQueryClient();
  const [open, setOpen] = useState(false);
  const box = useRef<HTMLDivElement>(null);

  useEffect(() => {
    if (!open) return;
    const down = (e: MouseEvent) => {
      if (!box.current?.contains(e.target as Node)) setOpen(false);
    };
    const key = (e: KeyboardEvent) => e.key === 'Escape' && setOpen(false);
    document.addEventListener('mousedown', down);
    document.addEventListener('keydown', key);
    return () => {
      document.removeEventListener('mousedown', down);
      document.removeEventListener('keydown', key);
    };
  }, [open]);

  if (!admin) return null;
  return (
    <div ref={box} className="relative">
      <button
        type="button"
        onClick={() => setOpen((o) => !o)}
        aria-haspopup="menu"
        aria-expanded={open}
        className="flex h-11 items-center gap-2 rounded-lg pr-2 pl-1.5 hover:bg-bg"
      >
        <Avatar name={admin.name} url={profile.data?.avatar_url ?? null} className="size-8 text-sm" />
        <span className="hidden max-w-[140px] truncate text-sm font-medium text-ink sm:inline">{admin.name}</span>
        <ChevronDown className="size-4 text-soft" aria-hidden />
      </button>
      {open && (
        <div role="menu" className="absolute right-0 mt-1 w-60 rounded-xl border border-line bg-white p-1.5 shadow-lg shadow-ink/5">
          <div className="px-3 py-2">
            <p className="truncate text-sm font-semibold text-ink">{admin.name}</p>
            <p className="truncate text-[13px] text-soft">{admin.role}</p>
          </div>
          <div className="my-1 h-px bg-line" />
          <Link
            role="menuitem"
            href="/account"
            onClick={() => setOpen(false)}
            className="flex h-11 items-center gap-2.5 rounded-lg px-3 text-sm text-ink hover:bg-bg"
          >
            <UserRound className="size-4 text-soft" aria-hidden />
            আমার অ্যাকাউন্ট
          </Link>
          <button
            type="button"
            role="menuitem"
            onClick={() => void logout(router, () => qc.clear())}
            className="flex h-11 w-full items-center gap-2.5 rounded-lg px-3 text-sm text-bad hover:bg-bg"
          >
            <LogOut className="size-4" aria-hidden />
            লগআউট
          </button>
        </div>
      )}
    </div>
  );
}
