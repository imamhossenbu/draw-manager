// manager-reset-password: a committee manager sets a temporary password for a member
// who has no verified email. JWT verification is ON (default deploy):
//   supabase functions deploy manager-reset-password
//
// Body: {"committee_id": uuid, "user_id": uuid}  ->  {"temp_password": "ABCD2345"}
import { createClient } from "npm:@supabase/supabase-js@2";

const ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"; // 31 chars, no look-alikes
const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...CORS, "Content-Type": "application/json" } });

/** 8 chars, uniform over the alphabet (rejection sampling, no modulo bias). */
function tempPassword(): string {
  const limit = 256 - (256 % ALPHABET.length);
  let out = "";
  while (out.length < 8) {
    for (const b of crypto.getRandomValues(new Uint8Array(16))) {
      if (b < limit && out.length < 8) out += ALPHABET[b % ALPHABET.length];
    }
  }
  return out;
}

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return json({ error: "METHOD_NOT_ALLOWED" }, 405);
  const authz = req.headers.get("Authorization");
  if (!authz) return json({ error: "UNAUTHENTICATED" }, 401);

  let body: { committee_id?: string; user_id?: string };
  try {
    body = await req.json();
  } catch {
    return json({ error: "BAD_REQUEST" }, 400);
  }
  const { committee_id, user_id } = body;
  if (!committee_id || !user_id || !UUID.test(committee_id) || !UUID.test(user_id)) {
    return json({ error: "BAD_REQUEST" }, 400);
  }

  const url = Deno.env.get("SUPABASE_URL")!;
  // caller-scoped client: the permission check must run under the caller's JWT
  const caller = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, {
    global: { headers: { Authorization: authz } },
    auth: { persistSession: false },
  });
  const { data: me, error: meErr } = await caller.auth.getUser();
  if (meErr || !me?.user) return json({ error: "UNAUTHENTICATED" }, 401);

  // point-in-time check, done right before the reset in this same request
  const { data: allowed, error: chkErr } = await caller.rpc("can_manager_reset_password", {
    p_committee: committee_id,
    p_user: user_id,
  });
  if (chkErr) {
    console.error("can_manager_reset_password failed", chkErr.code);
    return json({ error: "CHECK_FAILED" }, 500);
  }
  if (allowed !== true) return json({ error: "RESET_NOT_ALLOWED" }, 403);

  const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
  const password = tempPassword();

  // flag first: if anything after this fails, the user is still forced to change their password
  const { error: pErr } = await admin.from("profiles").update({ must_change_password: true }).eq("id", user_id);
  if (pErr) {
    console.error("profile update failed", pErr.code);
    return json({ error: "RESET_FAILED" }, 500);
  }
  const { error: upErr } = await admin.auth.admin.updateUserById(user_id, { password });
  if (upErr) {
    console.error("updateUserById failed", upErr.status);
    return json({ error: "RESET_FAILED" }, 500);
  }
  // kill every existing session (refresh tokens); best effort, the password is already changed
  const { error: soErr } = await admin.rpc("_revoke_user_sessions", { p_user: user_id });
  if (soErr) console.warn("session revoke failed", soErr.code);

  // the audit row is mandatory: without it the caller gets an error (and can simply retry)
  const { error: lErr } = await admin.from("activity_log").insert({
    committee_id,
    actor_id: me.user.id,
    table_name: "auth",
    row_id: user_id,
    action: "reset_password",
  });
  if (lErr) {
    console.error("activity_log insert failed", lErr.code);
    return json({ error: "AUDIT_FAILED" }, 500);
  }

  return json({ temp_password: password });
});
