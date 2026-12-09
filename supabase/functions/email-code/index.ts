// email-code: 6-digit email codes for (a) verifying a user's email, (b) resetting a forgotten password.
// Deploy with JWT verification off (reset has no session); actions that need a user check the JWT inside:
//   supabase functions deploy email-code --no-verify-jwt
//   supabase secrets set RESEND_API_KEY=... EMAIL_FROM="Draw Manager <no-reply@your-domain>"
//
// Actions (POST JSON):
//   send_verify    {email}                          (JWT)  -> {ok:true} | 503 EMAIL_NOT_CONFIGURED
//   confirm_verify {code}                           (JWT)  -> {ok:true} | 400 INVALID_CODE
//   send_reset     {phone}                          -> {ok:true} always (never reveals whether the phone has an email)
//   confirm_reset  {phone, code, new_password}      -> {ok:true} | 400 INVALID_CODE
// Codes are stored only as sha256(user_id:code), live 10 minutes, die after 5 wrong tries.
import { createClient, SupabaseClient } from "npm:@supabase/supabase-js@2";

const TTL_MS = 10 * 60 * 1000;
const MIN_GAP_MS = 60 * 1000;
const MAX_PER_HOUR = 5;
const MAX_ATTEMPTS = 5;

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...CORS, "Content-Type": "application/json" } });

const adminDb = (): SupabaseClient =>
  createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false },
  });

type Purpose = "verify" | "reset";

// ---------- helpers ----------
const DIGITS = "০১২৩৪৫৬৭৮৯";
/** '01712-345678' / '+8801712345678' / Bangla digits -> '+8801712345678', or null. */
function normalizePhone(raw: unknown): string | null {
  if (typeof raw !== "string") return null;
  let s = raw.replace(/[০-৯]/g, (d) => String(DIGITS.indexOf(d))).replace(/[\s\-().]/g, "");
  if (s.startsWith("+")) s = s.slice(1);
  if (s.startsWith("880")) s = s.slice(3);
  else if (s.startsWith("0")) s = s.slice(1);
  return /^1[3-9][0-9]{8}$/.test(s) ? `+880${s}` : null;
}

function newCode(): string {
  const limit = 4294967296 - (4294967296 % 1000000);
  for (;;) {
    const [n] = crypto.getRandomValues(new Uint32Array(1));
    if (n < limit) return String(n % 1000000).padStart(6, "0");
  }
}

async function hashCode(userId: string, code: string): Promise<string> {
  const buf = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(`${userId}:${code}`));
  return [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

function safeEqual(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let d = 0;
  for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return d === 0;
}

const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

/** Sends via Resend. Returns false when not configured or the send failed. */
async function sendMail(to: string, purpose: Purpose, code: string): Promise<{ ok: boolean; configured: boolean }> {
  const key = Deno.env.get("RESEND_API_KEY");
  const from = Deno.env.get("EMAIL_FROM");
  if (!key || !from) return { ok: false, configured: false };
  const subject = purpose === "verify" ? "ইমেইল যাচাইয়ের কোড" : "পাসওয়ার্ড রিসেটের কোড";
  const lead = purpose === "verify" ? "আপনার ইমেইল যাচাইয়ের কোড" : "পাসওয়ার্ড রিসেটের কোড";
  const res = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
    body: JSON.stringify({
      from,
      to: [to],
      subject,
      text: `${lead}: ${code}\nকোডটি ১০ মিনিট পর্যন্ত চলবে। এটি কাউকে বলবেন না।`,
    }),
  });
  if (!res.ok) console.error("resend failed", res.status);
  return { ok: res.ok, configured: true };
}

/** Throttle + create + mail. Returns a status the caller maps to a response. */
async function issueCode(
  sb: SupabaseClient,
  userId: string,
  purpose: Purpose,
  email: string,
): Promise<"sent" | "throttled" | "not_configured" | "send_failed"> {
  if (!Deno.env.get("RESEND_API_KEY") || !Deno.env.get("EMAIL_FROM")) return "not_configured";
  const hourAgo = new Date(Date.now() - 3600_000).toISOString();
  const { data: recent, error } = await sb.from("email_codes").select("created_at")
    .eq("user_id", userId).gte("created_at", hourAgo).order("created_at", { ascending: false });
  if (error) throw new Error("throttle lookup failed");
  if (recent.length >= MAX_PER_HOUR) return "throttled";
  if (recent.length && Date.now() - new Date(recent[0].created_at).getTime() < MIN_GAP_MS) return "throttled";

  // a new code replaces any earlier open one of the same purpose
  await sb.from("email_codes").update({ consumed_at: new Date().toISOString() })
    .eq("user_id", userId).eq("purpose", purpose).is("consumed_at", null);

  const code = newCode();
  const { data: row, error: insErr } = await sb.from("email_codes").insert({
    user_id: userId,
    purpose,
    email,
    code_hash: await hashCode(userId, code),
    expires_at: new Date(Date.now() + TTL_MS).toISOString(),
  }).select("id").single();
  if (insErr) throw new Error("insert failed");

  const sent = await sendMail(email, purpose, code);
  if (!sent.ok) {
    // a failed send must not eat the user's hourly quota
    await sb.from("email_codes").delete().eq("id", row.id);
    return sent.configured ? "send_failed" : "not_configured";
  }
  return "sent";
}

/** Checks a code. Counts wrong tries; the code dies after MAX_ATTEMPTS. Returns the row on success. */
async function checkCode(
  sb: SupabaseClient,
  userId: string,
  purpose: Purpose,
  code: unknown,
): Promise<{ id: string; email: string | null } | null> {
  if (typeof code !== "string" || !/^[0-9]{6}$/.test(code)) return null;
  const { data: row } = await sb.from("email_codes")
    .select("id, email, code_hash, attempts, expires_at")
    .eq("user_id", userId).eq("purpose", purpose).is("consumed_at", null)
    .order("created_at", { ascending: false }).limit(1).maybeSingle();
  if (!row || row.attempts >= MAX_ATTEMPTS || new Date(row.expires_at).getTime() < Date.now()) return null;

  if (safeEqual(row.code_hash, await hashCode(userId, code))) {
    // single use: only one concurrent request can flip consumed_at
    const { data: won } = await sb.from("email_codes").update({ consumed_at: new Date().toISOString() })
      .eq("id", row.id).is("consumed_at", null).select("id");
    return won?.length ? { id: row.id, email: row.email } : null;
  }
  const attempts = row.attempts + 1;
  await sb.from("email_codes").update({
    attempts,
    ...(attempts >= MAX_ATTEMPTS ? { consumed_at: new Date().toISOString() } : {}),
  }).eq("id", row.id);
  return null;
}

async function callerId(req: Request): Promise<string | null> {
  const authz = req.headers.get("Authorization");
  if (!authz) return null;
  const c = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, {
    global: { headers: { Authorization: authz } },
    auth: { persistSession: false },
  });
  const { data, error } = await c.auth.getUser();
  return error || !data?.user ? null : data.user.id;
}

// ---------- handler ----------
Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return json({ error: "METHOD_NOT_ALLOWED" }, 405);
  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return json({ error: "BAD_REQUEST" }, 400);
  }
  const sb = adminDb();
  try {
    switch (body.action) {
      case "send_verify": {
        const uid = await callerId(req);
        if (!uid) return json({ error: "UNAUTHENTICATED" }, 401);
        const email = typeof body.email === "string" ? body.email.trim().toLowerCase() : "";
        if (!EMAIL_RE.test(email) || email.length > 254) return json({ error: "INVALID_EMAIL" }, 400);
        const { data: taken } = await sb.from("profiles").select("id")
          .ilike("email", email).eq("email_verified", true).neq("id", uid).limit(1);
        if (taken?.length) return json({ error: "EMAIL_TAKEN" }, 409);
        const r = await issueCode(sb, uid, "verify", email);
        if (r === "not_configured") return json({ error: "EMAIL_NOT_CONFIGURED" }, 503);
        if (r === "throttled") return json({ error: "TOO_MANY_REQUESTS" }, 429);
        if (r === "send_failed") return json({ error: "SEND_FAILED" }, 502);
        return json({ ok: true });
      }

      case "confirm_verify": {
        const uid = await callerId(req);
        if (!uid) return json({ error: "UNAUTHENTICATED" }, 401);
        const row = await checkCode(sb, uid, "verify", body.code);
        if (!row?.email) return json({ error: "INVALID_CODE" }, 400);
        const { error } = await sb.from("profiles").update({ email: row.email, email_verified: true }).eq("id", uid);
        if (error) {
          console.error("profile update failed", error.code);
          return json({ error: error.code === "23505" ? "EMAIL_TAKEN" : "UPDATE_FAILED" }, error.code === "23505" ? 409 : 500);
        }
        return json({ ok: true });
      }

      case "send_reset": {
        // always {ok:true}: nothing here may reveal whether the phone exists or has an email
        const phone = normalizePhone(body.phone);
        if (phone) {
          const { data: p } = await sb.from("profiles").select("id, email, email_verified, is_blocked")
            .eq("phone", phone).maybeSingle();
          if (p && p.email && p.email_verified && !p.is_blocked) {
            const r = await issueCode(sb, p.id, "reset", p.email);
            if (r !== "sent") console.warn("send_reset not sent:", r);
          }
        }
        return json({ ok: true });
      }

      case "confirm_reset": {
        const password = body.new_password;
        if (typeof password !== "string" || password.length < 6 || password.length > 72) {
          return json({ error: "WEAK_PASSWORD" }, 400);
        }
        const phone = normalizePhone(body.phone);
        const invalid = () => json({ error: "INVALID_CODE" }, 400);
        if (!phone) return invalid();
        const { data: p } = await sb.from("profiles").select("id, email_verified, is_blocked")
          .eq("phone", phone).maybeSingle();
        if (!p || !p.email_verified || p.is_blocked) return invalid();
        if (!(await checkCode(sb, p.id, "reset", body.code))) return invalid();

        const { error: upErr } = await sb.auth.admin.updateUserById(p.id, { password });
        if (upErr) {
          console.error("updateUserById failed", upErr.status);
          return json({ error: "RESET_FAILED" }, 500);
        }
        const { error: soErr } = await sb.rpc("_revoke_user_sessions", { p_user: p.id });
        if (soErr) console.warn("session revoke failed", soErr.code);
        await sb.from("profiles").update({ must_change_password: false }).eq("id", p.id);
        return json({ ok: true });
      }

      default:
        return json({ error: "UNKNOWN_ACTION" }, 400);
    }
  } catch (e) {
    console.error("email-code failed", (e as Error)?.message);
    return json({ error: "SERVER_ERROR" }, 500);
  }
});
