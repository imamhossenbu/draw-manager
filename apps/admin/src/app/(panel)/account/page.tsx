'use client';

import { useRouter } from 'next/navigation';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { Check, LogOut } from 'lucide-react';
import { PageHeader } from '@/components/layout/page-header';
import { Button, Card, Skeleton } from '@/components/ui';
import { ChangePasswordForm } from '@/features/auth/change-password-form';
import { logout } from '@/features/auth/redirect';
import { useAdmin } from '@/features/auth/use-admin';
import { bnDigits } from '@/lib/format';
import { PERMISSIONS } from '@/lib/permissions';
import { supabase } from '@/lib/supabase';

export default function AccountPage() {
  const { admin } = useAdmin();
  const router = useRouter();
  const qc = useQueryClient();
  const profile = useQuery({
    queryKey: ['admin', 'account', admin?.user_id],
    enabled: Boolean(admin),
    queryFn: async () => {
      const { data, error } = await supabase
        .from('profiles')
        .select('must_change_password, full_name, phone')
        .eq('id', admin!.user_id)
        .maybeSingle();
      if (error) throw error;
      return data as { full_name: string; phone: string | null } | null;
    },
  });
  if (!admin) return null;
  const mine = PERMISSIONS.filter((p) => admin.permissions.includes(p.key));
  const phone = profile.data?.phone;

  return (
    <div className="max-w-2xl space-y-5">
      <PageHeader title="আমার অ্যাকাউন্ট" />
      <Card title="পরিচয়">
        <dl className="grid grid-cols-[110px_1fr] gap-y-3 text-[15px]">
          <dt className="text-soft">নাম</dt>
          <dd className="text-ink">{admin.name}</dd>
          <dt className="text-soft">ফোন</dt>
          <dd className="text-ink">{profile.isPending ? <Skeleton className="h-5 w-32" /> : phone ? bnDigits(phone) : '—'}</dd>
          <dt className="text-soft">ভূমিকা</dt>
          <dd className="text-ink">{admin.role}</dd>
        </dl>
      </Card>
      <Card title="আপনার অনুমতি" description={admin.is_super ? 'সুপার অ্যাডমিন: সব অনুমতি আছে' : undefined}>
        {mine.length === 0 ? (
          <p className="text-sm text-soft">কোনো বিশেষ অনুমতি নেই; শুধু ড্যাশবোর্ড দেখতে পারবেন।</p>
        ) : (
          <ul className="space-y-2.5">
            {mine.map((p) => (
              <li key={p.key} className="flex items-start gap-2.5">
                <Check className="mt-0.5 size-4 shrink-0 text-ok" aria-hidden />
                <span className="text-[15px] text-ink">
                  {p.label}
                  <span className="block text-[13px] text-soft">{p.help}</span>
                </span>
              </li>
            ))}
          </ul>
        )}
      </Card>
      <Card title="পাসওয়ার্ড বদলান">
        <ChangePasswordForm />
      </Card>
      <Button variant="secondary" icon={LogOut} onClick={() => void logout(router, () => qc.clear())}>
        লগআউট
      </Button>
    </div>
  );
}
