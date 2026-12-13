import { Suspense } from 'react';
import { UserDetailView } from '@/features/users/user-detail';

export default function UserViewPage() {
  return (
    <Suspense>
      <UserDetailView />
    </Suspense>
  );
}
