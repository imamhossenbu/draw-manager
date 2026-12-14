'use client';

import { useQuery } from '@tanstack/react-query';
import { useAdmin } from '@/features/auth/use-admin';
import { supabase } from '@/lib/supabase';

export interface MyProfile {
  full_name: string;
  phone: string | null;
  avatar_url: string | null;
}

export const MY_PROFILE_KEY = (uid: string) => ['admin', 'account', uid];

/** The signed-in admin's own profile row (name, phone, photo). */
export function useMyProfile() {
  const { admin } = useAdmin();
  return useQuery({
    queryKey: MY_PROFILE_KEY(admin?.user_id ?? ''),
    enabled: Boolean(admin),
    queryFn: async () => {
      const { data, error } = await supabase
        .from('profiles')
        .select('full_name, phone, avatar_url')
        .eq('id', admin!.user_id)
        .maybeSingle();
      if (error) throw error;
      return data as MyProfile | null;
    },
  });
}
