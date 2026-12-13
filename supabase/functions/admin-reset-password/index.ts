// admin-reset-password: a super-admin-panel user with users.reset_password sets a temporary
// password for an app user. JWT verification ON (default deploy):
//   supabase functions deploy admin-reset-password
//
// Body: {"user_id": uuid}  ->  {"temp_password": "ABCD2345"}
import { createClient } from "npm:@supabase/supabase-js@2";
import { handle } from "./handler.ts";

const url = Deno.env.get("SUPABASE_URL")!;

Deno.serve((req) =>
  handle(req, {
    callerClient: (authz) =>
      createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, {
        global: { headers: { Authorization: authz } },
        auth: { persistSession: false },
      }),
    adminClient: () => createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } }),
  })
);
