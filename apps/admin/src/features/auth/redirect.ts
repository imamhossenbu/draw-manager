import type { useRouter } from 'next/navigation';
import { isAuthError } from '@/lib/errors';
import { supabase } from '@/lib/supabase';

type Router = ReturnType<typeof useRouter>;

/** `?next=` guard: only same-app relative paths survive (no //host, no scheme, no backslash, never /login). */
export function safeNext(raw: string | null | undefined): string {
  if (!raw || !raw.startsWith('/') || raw.startsWith('//') || raw.includes('\\')) return '/';
  if (raw === '/login' || raw.startsWith('/login/') || raw.startsWith('/login?')) return '/';
  try {
    if (new URL(raw, 'http://x.invalid').origin !== 'http://x.invalid') return '/';
  } catch {
    return '/';
  }
  return raw;
}

export function loginUrl(path: string): string {
  return path && path !== '/' ? `/login?next=${encodeURIComponent(path)}` : '/login';
}

// Latest router/pathname, kept by Providers so the React Query error handlers (created once) can redirect.
const where: { router: Router | null; pathname: string } = { router: null, pathname: '/' };
export function setAuthLocation(router: Router, pathname: string) {
  where.router = router;
  where.pathname = pathname;
}

/** React Query onError hook: an auth failure signs out and returns to login with ?next=. */
export function onAuthFailure(e: unknown, clearCache: () => void) {
  if (!isAuthError(e) || !where.router) return;
  void forceLogin(where.router, where.pathname, clearCache);
}

// An explicit logout must land on a clean /login, not /login?next=/account.
let intentionalLogout = false;
// Several queries can fail at once; only the first triggers the sign-out.
let forcing = false;

export function clearRedirectGuard() {
  forcing = false;
  intentionalLogout = false;
}

/** Where the gate sends a visitor with no session. */
export function loginTarget(pathWithSearch: string): string {
  return intentionalLogout ? '/login' : loginUrl(pathWithSearch);
}

export async function logout(router: Router, clearCache: () => void) {
  intentionalLogout = true;
  await supabase.auth.signOut({ scope: 'local' }).catch(() => {});
  clearCache();
  router.replace('/login');
}

/** Session is gone or the server refused us as an admin: sign out locally and go to login, remembering the page. */
export async function forceLogin(router: Router, pathname: string, clearCache: () => void) {
  if (forcing || pathname.startsWith('/login')) return;
  forcing = true;
  const here = pathname + (typeof window === 'undefined' ? '' : window.location.search);
  await supabase.auth.signOut({ scope: 'local' }).catch(() => {});
  clearCache();
  router.replace(loginUrl(here));
}
