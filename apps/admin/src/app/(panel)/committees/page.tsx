import { Suspense } from 'react';
import { CommitteeList } from '@/features/committees/committee-list';

export default function CommitteesPage() {
  return (
    <Suspense>
      <CommitteeList />
    </Suspense>
  );
}
