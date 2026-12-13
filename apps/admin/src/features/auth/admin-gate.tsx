'use client';

import { useEffect, type ReactNode } from 'react';
import { usePathname, useRouter } from 'next/navigation';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { TriangleAlert } from 'lucide-react';
import { Button, EmptyState, Skeleton } from '@/components/ui';
import { supabase } from '@/lib/supabase';
import { ChangePasswordForm } from './change-password-form';
import { forceLogin, loginTarget } from './redirect';
import { AdminContext, useAdminLoader } from './use-admin';
import { useSession } from './use-session';

function FullScreen({ children }: { children: ReactNode }) {
  return <main className="grid min-h-dvh place-items-center px-4">{children}</main>;
}

/** Everything under (panel) needs a session, an active admin row and a non-temporary password. */
export function AdminGate({ children }: { children: ReactNode }) {
  const router = useRouter();
  const pathname = usePathname();
  const qc = useQueryClient();
  const { session, loading: sessionLoading } = useSession();
  const me = useAdminLoader(session);
  const admin = me.data ?? null;

  const profile = useQuery({
    queryKey: ['admin', 'profile', session?.user.id],
    enabled: Boolean(admin),
    queryFn: async () => {
      const { data, error } = await supabase
        .from('profiles')
        .select('must_change_password')
        .eq('id', session!.user.id)
        .maybeSingle();
      if (error) throw error;
      return Boolean(data?.must_change_password);
    },
  });

  const signedOut = !sessionLoading && !session;
  const notAdmin = Boolean(session) && me.isSuccess && me.data === null;

  useEffect(() => {
    if (signedOut) {
      const here = pathname + window.location.search;
      router.replace(loginTarget(here));
    } else if (notAdmin) {
      void forceLogin(router, pathname, () => qc.clear());
    }
  }, [signedOut, notAdmin, pathname, router, qc]);

  const failed = me.error ?? profile.error;
  if (failed) {
    return (
      <FullScreen>
        <EmptyState
          icon={TriangleAlert}
          title="লোড করা যায়নি"
          body="ইন্টারনেট সংযোগ দেখে আবার চেষ্টা করুন।"
          action={
            <Button
              onClick={() => {
                void me.refetch();
                void profile.refetch();
              }}
            >
              আবার চেষ্টা করুন
            </Button>
          }
        />
      </FullScreen>
    );
  }

  if (sessionLoading || signedOut || notAdmin || me.isPending || profile.isPending || !admin) {
    return (
      <FullScreen>
        <div className="w-60 space-y-3" role="status" aria-label="লোড হচ্ছে">
          <Skeleton className="h-6 w-3/4" />
          <Skeleton className="h-4 w-full" />
          <Skeleton className="h-4 w-2/3" />
        </div>
      </FullScreen>
    );
  }

  if (profile.data) {
    return (
      <FullScreen>
        <div className="w-full max-w-[400px] rounded-2xl border border-line bg-white p-7">
          <h1 className="text-lg font-semibold text-ink">নতুন পাসওয়ার্ড বসান</h1>
          <p className="mt-1 mb-5 text-sm text-soft">আপনি অস্থায়ী পাসওয়ার্ড দিয়ে ঢুকেছেন। চালিয়ে যেতে নিজের পাসওয়ার্ড বসান।</p>
          <ChangePasswordForm onDone={() => void qc.invalidateQueries({ queryKey: ['admin', 'profile'] })} />
        </div>
      </FullScreen>
    );
  }

  return <AdminContext.Provider value={{ admin, loading: false }}>{children}</AdminContext.Provider>;
}
