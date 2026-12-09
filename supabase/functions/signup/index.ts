// signup: creates an account from phone + password + name.
// Supabase Auth refuses the synthetic login email on public signup (its domain has no mail records),
// so the account is created here with the admin API, already confirmed. The app then signs in with
// signInWithPassword(email: "<8801XXXXXXXXX>@phone.drawmanager.app", password).
// JWT verification is OFF (the caller has no account yet):
//   supabase functions deploy signup --no-verify-jwt
//
// Body: {"full_name": "করিম", "phone": "01712345678", "password": "..."} -> 200 {"ok": true, "phone": "+8801712345678"}
// Errors: 400 INVALID_PHONE | WEAK_PASSWORD | INVALID_NAME | BAD_REQUEST, 409 PHONE_TAKEN,
//         429 TOO_MANY_REQUESTS (5 per IP per hour, 200 per hour overall), 500 SIGNUP_FAILED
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

  let body: { full_name?: unknown; phone?: unknown; password?: unknown };
  try {
    body = await req.json();
  } catch {
    return json({ error: "BAD_REQUEST" }, 400);
  }
  const { full_name, phone, password } = body;
  if (typeof phone !== "string" || phone.length > 40 || typeof password !== "string") {
    return json({ error: "BAD_REQUEST" }, 400);
  }
  const name = typeof full_name === "string" ? full_name.trim() : "";
  if (name.length > 60) return json({ error: "INVALID_NAME" }, 400);
  if (password.length < 6 || password.length > 72) return json({ error: "WEAK_PASSWORD" }, 400);

  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false },
  });

  const { data: norm, error: normErr } = await admin.rpc("normalize_phone", { p: phone });
  if (normErr || typeof norm !== "string") return json({ error: "INVALID_PHONE" }, 400);

  const { data: taken } = await admin.from("profiles").select("id").eq("phone", norm).maybeSingle();
  if (taken) return json({ error: "PHONE_TAKEN" }, 409);

  const ip = (req.headers.get("x-forwarded-for") ?? "").split(",")[0].trim();
  const { data: allowed, error: thrErr } = await admin.rpc("_signup_allowed", { p_ip: ip });
  if (thrErr) {
    console.error("throttle failed", thrErr.code);
    return json({ error: "SIGNUP_FAILED" }, 500);
  }
  if (!allowed) return json({ error: "TOO_MANY_REQUESTS" }, 429);

  const { error: createErr } = await admin.auth.admin.createUser({
    email: `${norm.slice(1)}@phone.drawmanager.app`,
    password,
    email_confirm: true,
    user_metadata: { phone: norm, full_name: name },
  });
  if (createErr) {
    const msg = (createErr.message ?? "").toLowerCase();
    // a racing signup for the same number (auth email unique or our PHONE_TAKEN trigger)
    if (msg.includes("already") || msg.includes("phone_taken") || msg.includes("duplicate")) {
      return json({ error: "PHONE_TAKEN" }, 409);
    }
    console.error("createUser failed", createErr.status);
    return json({ error: "SIGNUP_FAILED" }, 500);
  }
  return json({ ok: true, phone: norm });
});
