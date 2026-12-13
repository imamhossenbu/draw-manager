'use client';

import { Card } from '@/components/ui';
import { PageHeader } from '@/components/layout/page-header';
import { RequirePerm } from '@/features/auth/can';
import { BroadcastForm } from './broadcast-form';
import { BroadcastHistory } from './broadcast-history';

export function BroadcastPage() {
  return (
    <RequirePerm perm="broadcast">
      <PageHeader title="Notification পাঠান" description="ইউজারদের ফোনে push ও অ্যাপের নোটিফিকেশন তালিকায় যাবে।" />
      <div className="space-y-5">
        <BroadcastForm />
        <Card title="আগে পাঠানো" padded={false}>
          <BroadcastHistory />
        </Card>
      </div>
    </RequirePerm>
  );
}
