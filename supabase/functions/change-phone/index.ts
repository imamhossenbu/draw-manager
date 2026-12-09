// change-phone: changes the caller's login phone. The current password is verified here (server-side).
// JWT verification is ON:
//   supabase functions deploy change-phone
//
// Body: {"current_password": "...", "new_phone": "01712345678"} -> {"phone": "+8801712345678"}
// Errors: 401 WRONG_PASSWORD, 400 INVALID_PHONE, 409 PHONE_TAKEN
import { createClient } from "npm:@supabase/supabase-js@2";

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...CORS, "Content-Type": "application/json" } });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return json({ error: "METHOD_NOT_ALLOWED" }, 405);
  const authz = req.headers.get("Authorization");
  if (!authz) return json({ error: "UNAUTHENTICATED" }, 401);

  let body: { current_password?: unknown; new_phone?: unknown };
  try {
    body = await req.json();
  } catch {
    return json({ error: "BAD_REQUEST" }, 400);
  }
  const { current_password, new_phone } = body;
  if (typeof current_password !== "string" || !current_password || current_password.length > 200 ||
      typeof new_phone !== "string" || new_phone.length > 40) {
    return json({ error: "BAD_REQUEST" }, 400);
  }

  const url = Deno.env.get("SUPABASE_URL")!;
  const anon = Deno.env.get("SUPABASE_ANON_KEY")!;
  const callerClient = createClient(url, anon, {
    global: { headers: { Authorization: authz } },
    auth: { persistSession: false },
  });
  const { data: me, error: meErr } = await callerClient.auth.getUser();
  if (meErr || !me?.user?.email) return json({ error: "UNAUTHENTICATED" }, 401);
  const uid = me.user.id;

  // verify the current password against the caller's current login email
  const pw = createClient(url, anon, { auth: { persistSession: false, autoRefreshToken: false } });
  const { data: login, error: loginErr } = await pw.auth.signInWithPassword({
    email: me.user.email,
    password: current_password,
  });
  if (loginErr || !login?.session) return json({ error: "WRONG_PASSWORD" }, 401);

  const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
  const { data: oldPhone, error: chErr } = await admin.rpc("_change_phone", { p_user: uid, p_new_phone: new_phone });
  if (chErr) {
    if (chErr.hint === "PHONE_TAKEN") return json({ error: "PHONE_TAKEN" }, 409);
    if (chErr.hint === "INVALID_PHONE") return json({ error: "INVALID_PHONE" }, 400);
    console.error("_change_phone failed", chErr.code);
    return json({ error: "CHANGE_FAILED" }, 500);
  }

  const { data: prof } = await admin.from("profiles").select("phone").eq("id", uid).single();
  const phone = prof?.phone as string | undefined;
  if (!phone) return json({ error: "CHANGE_FAILED" }, 500);
  if (phone === oldPhone) return json({ phone }); // same number, nothing to do

  // keep the login email in step with the phone ("+8801..." -> "8801...@phone.drawmanager.app")
  const { error: authErr } = await admin.auth.admin.updateUserById(uid, {
    email: `${phone.slice(1)}@phone.drawmanager.app`,
    email_confirm: true,
  });
  if (authErr) {
    console.error("auth email update failed", authErr.status);
    const { error: revErr } = await admin.rpc("_change_phone", { p_user: uid, p_new_phone: oldPhone });
    if (revErr) console.error("revert failed", revErr.code);
    return json({ error: "CHANGE_FAILED" }, 500);
  }
  return json({ phone });
});
