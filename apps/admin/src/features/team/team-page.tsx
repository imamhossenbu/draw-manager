'use client';

import { useState } from 'react';
import { useQuery } from '@tanstack/react-query';
import { Button, Skeleton, Tabs } from '@/components/ui';
import { PageHeader } from '@/components/layout/page-header';
import { RequirePerm } from '@/features/auth/can';
import { friendlyError } from '@/lib/errors';
import { AdminsTab } from './admins-tab';
import { listRoles, listTeam } from './api';
import { RolesTab } from './roles-tab';

function Body() {
  const [tab, setTab] = useState('admins');
  const team = useQuery({ queryKey: ['team', 'admins'], queryFn: listTeam });
  const roles = useQuery({ queryKey: ['team', 'roles'], queryFn: listRoles });
  const error = team.error ?? roles.error;

  return (
    <>
      <PageHeader title="টিম" />
      <Tabs
        label="টিম"
        value={tab}
        onChange={setTab}
        className="mb-4"
        items={[
          { value: 'admins', label: 'অ্যাডমিন', count: team.data?.length },
          { value: 'roles', label: 'রোল', count: roles.data?.length },
        ]}
      />
      {team.isError || roles.isError ? (
        <div className="flex flex-col items-center gap-3 rounded-xl border border-line bg-white px-6 py-10 text-center">
          <p className="text-sm text-bad">{friendlyError(error)}</p>
          <Button
            variant="secondary"
            onClick={() => {
              void team.refetch();
              void roles.refetch();
            }}
          >
            আবার চেষ্টা করুন
          </Button>
        </div>
      ) : !team.data || !roles.data ? (
        <div className="space-y-3">
          {[0, 1, 2].map((i) => (
            <Skeleton key={i} className="h-12 w-full" />
          ))}
        </div>
      ) : tab === 'admins' ? (
        <AdminsTab team={team.data} roles={roles.data} />
      ) : (
        <RolesTab roles={roles.data} team={team.data} />
      )}
    </>
  );
}

export function TeamPage() {
  return (
    <RequirePerm perm="admins.manage">
      <Body />
    </RequirePerm>
  );
}
