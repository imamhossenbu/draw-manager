'use client';

import { useQuery } from '@tanstack/react-query';
import { Button, Skeleton } from '@/components/ui';
import { PageHeader } from '@/components/layout/page-header';
import { RequirePerm } from '@/features/auth/can';
import { friendlyError } from '@/lib/errors';
import { getAppConfig } from './api';
import { AppControlForm, CONFIG_KEY } from './app-control-form';

function Body() {
  const q = useQuery({ queryKey: CONFIG_KEY, queryFn: getAppConfig });
  if (q.isError)
    return (
      <div className="flex flex-col items-center gap-3 px-6 py-10 text-center">
        <p className="text-sm text-bad">{friendlyError(q.error)}</p>
        <Button variant="secondary" onClick={() => q.refetch()}>
          আবার চেষ্টা করুন
        </Button>
      </div>
    );
  if (!q.data)
    return (
      <div className="space-y-4" aria-busy>
        <Skeleton className="h-40" />
        <Skeleton className="h-56" />
      </div>
    );
  // Remount after each save so the form re-reads the stored values.
  return <AppControlForm key={q.data.updated_at} config={q.data} />;
}

export function AppControlPage() {
  return (
    <RequirePerm perm="app_control">
      <PageHeader title="অ্যাপ কন্ট্রোল" description="ভার্সন, মেইনটেন্যান্স ও সাপোর্টের তথ্য। সেভ করলেই অ্যাপে কার্যকর হয়।" />
      <Body />
    </RequirePerm>
  );
}
