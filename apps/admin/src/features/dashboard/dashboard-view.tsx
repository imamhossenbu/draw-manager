'use client';

import Link from 'next/link';
import { useQuery } from '@tanstack/react-query';
import { BarChart3, ScrollText, Trophy } from 'lucide-react';
import { Button, Card, EmptyState, Skeleton, StatCard } from '@/components/ui';
import { PageHeader } from '@/components/layout/page-header';
import { Can, useCan } from '@/features/auth/can';
import { friendlyError } from '@/lib/errors';
import { bnDigits, fmtDateTime, money, relTime } from '@/lib/format';
import { fetchDashboard, fetchRecentAudit } from './api';
import { SignupChart } from './signup-chart';

function ErrorBox({ error, onRetry }: { error: unknown; onRetry: () => void }) {
  return (
    <div className="flex flex-col items-center gap-3 px-6 py-10 text-center">
      <p className="text-sm text-bad">{friendlyError(error)}</p>
      <Button variant="secondary" onClick={onRetry}>
        আবার চেষ্টা করুন
      </Button>
    </div>
  );
}

function RecentAudit() {
  const q = useQuery({ queryKey: ['dashboard', 'audit'], queryFn: fetchRecentAudit });
  return (
    <Card title="সাম্প্রতিক অ্যাডমিন কাজ" padded={false}>
      {q.isLoading ? (
        <div className="space-y-3 p-5">
          {[0, 1, 2].map((i) => (
            <Skeleton key={i} className="h-10 w-full" />
          ))}
        </div>
      ) : q.isError ? (
        <ErrorBox error={q.error} onRetry={() => q.refetch()} />
      ) : q.data!.rows.length === 0 ? (
        <EmptyState icon={ScrollText} title="এখনো কোনো কাজ নেই" />
      ) : (
        <ul className="divide-y divide-line">
          {q.data!.rows.map((r) => (
            <li key={r.id} className="flex flex-wrap items-center justify-between gap-x-4 gap-y-1 px-5 py-3 text-sm">
              <div className="min-w-0">
                {/* Raw action key until Task 14 adds the Bangla labels. */}
                <p className="font-medium text-ink">{r.action}</p>
                <p className="truncate text-soft">
                  {r.admin_name ?? 'অজানা'}
                  {r.target_label ? ` · ${r.target_label}` : ''}
                </p>
              </div>
              <time className="text-[13px] text-soft" dateTime={r.created_at} title={fmtDateTime(r.created_at)}>
                {relTime(r.created_at)}
              </time>
            </li>
          ))}
        </ul>
      )}
    </Card>
  );
}

export function DashboardView() {
  const q = useQuery({ queryKey: ['dashboard'], queryFn: fetchDashboard });
  const canAudit = useCan('audit.view');
  const d = q.data;
  const loading = q.isLoading;
  const empty = d ? d.daily.every((p) => p.users === 0 && p.committees === 0) : false;

  return (
    <>
      <PageHeader title="ড্যাশবোর্ড" />
      {q.isError ? (
        <Card>
          <ErrorBox error={q.error} onRetry={() => q.refetch()} />
        </Card>
      ) : (
        <div className="space-y-5">
          <div className="grid grid-cols-2 gap-3 lg:grid-cols-4">
            <StatCard label="মোট কমিটি" value={d?.committees_total ?? 0} loading={loading} />
            <StatCard label="মোট ইউজার" value={d?.users_total ?? 0} loading={loading} />
            <StatCard label="চলমান কমিটি" value={d?.committees_running ?? 0} loading={loading} />
            <StatCard label="এই মাসের ড্র" value={d?.draws_this_month ?? 0} loading={loading} />
          </div>

          <Card title="গত ৩০ দিনের নতুন ইউজার ও কমিটি">
            {loading ? (
              <Skeleton className="h-48 w-full" />
            ) : empty ? (
              <EmptyState icon={BarChart3} title="এখনো কোনো ডাটা নেই" />
            ) : (
              <SignupChart daily={d!.daily} />
            )}
          </Card>

          <div className={canAudit ? 'grid gap-5 lg:grid-cols-2' : ''}>
            <Card title="সাম্প্রতিক ড্র" padded={false}>
              {loading ? (
                <div className="space-y-3 p-5">
                  {[0, 1, 2].map((i) => (
                    <Skeleton key={i} className="h-10 w-full" />
                  ))}
                </div>
              ) : d!.recent_draws.length === 0 ? (
                <EmptyState icon={Trophy} title="এখনো কোনো ড্র হয়নি" />
              ) : (
                <ul className="divide-y divide-line">
                  {d!.recent_draws.map((r) => (
                    <li key={`${r.committee_id}-${r.number}`}>
                      <Link
                        href={`/committees/view?id=${r.committee_id}`}
                        className="flex min-h-12 flex-wrap items-center justify-between gap-x-4 gap-y-1 px-5 py-3 text-sm hover:bg-band/60"
                      >
                        <div className="min-w-0">
                          <p className="truncate font-medium text-ink">{r.committee_name}</p>
                          <p className="text-soft">
                            {bnDigits(r.number)} নম্বর ড্র · বিজয়ী {r.winner_label ?? '—'} · {money(r.pot)}
                          </p>
                        </div>
                        <time className="text-[13px] text-soft" dateTime={r.drawn_at}>
                          {fmtDateTime(r.drawn_at)}
                        </time>
                      </Link>
                    </li>
                  ))}
                </ul>
              )}
            </Card>
            <Can perm="audit.view">
              <RecentAudit />
            </Can>
          </div>
        </div>
      )}
    </>
  );
}
