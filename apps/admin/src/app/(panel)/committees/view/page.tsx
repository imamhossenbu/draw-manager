import { Suspense } from 'react';
import { CommitteeDetailView } from '@/features/committees/committee-detail';

export default function CommitteeViewPage() {
  return (
    <Suspense>
      <CommitteeDetailView />
    </Suspense>
  );
}
