'use client';

import { createContext, useContext } from 'react';
import { useQuery } from '@tanstack/react-query';
import type { Session } from '@supabase/supabase-js';
import { supabase } from '@/lib/supabase';
import type { PermissionKey } from '@/lib/permissions';

export type Admin = {
  user_id: string;
  name: string;
  role: string;
  is_super: boolean;
  permissions: PermissionKey[];
};

type AdminState = { admin: Admin | null; loading: boolean };

/** Provided by AdminGate, so pages under it never see a loading flicker. */
export const AdminContext = createContext<AdminState>({ admin: null, loading: true });

export function useAdmin(): AdminState {
  return useContext(AdminContext);
}

/** Fetches admin_me() for the gate. `data === null` means signed in but not an admin. */
export function useAdminLoader(session: Session | null) {
  return useQuery({
    queryKey: ['admin', 'me', session?.user.id],
    enabled: Boolean(session),
    staleTime: 5 * 60_000,
    queryFn: async (): Promise<Admin | null> => {
      const { data, error } = await supabase.rpc('admin_me');
      if (error) throw error;
      return (data as Admin | null) ?? null;
    },
  });
}
