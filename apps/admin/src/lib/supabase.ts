import { createClient, type SupabaseClient } from '@supabase/supabase-js';

// Never throws on import: next.config.ts guards the build, tests/dev may run without env.
export const supabase: SupabaseClient = createClient(
  process.env.NEXT_PUBLIC_SUPABASE_URL || 'http://localhost:54321',
  process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY || 'missing-key',
  {
    auth: {
      persistSession: true,
      autoRefreshToken: true,
      detectSessionInUrl: false,
      storageKey: 'dm-admin-auth',
    },
  },
);
