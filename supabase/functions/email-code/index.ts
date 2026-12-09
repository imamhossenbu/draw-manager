// email-code: 6-digit email codes for (a) verifying a user's email, (b) resetting a forgotten password.
// Deploy with JWT verification off (reset has no session); actions that need a user check the JWT inside:
//   supabase functions deploy email-code --no-verify-jwt
//   supabase secrets set SMTP_HOST=smtp.gmail.com SMTP_PORT=465 SMTP_USER=... SMTP_PASS=... EMAIL_FROM="..."
//   (or RESEND_API_KEY=... instead of the SMTP_* secrets)
//
// Actions (POST JSON):
//   send_verify    {email, current_password}        (JWT)  -> {ok:true} | 503 EMAIL_NOT_CONFIGURED
//   confirm_verify {code}                           (JWT)  -> {ok:true} | 400 INVALID_CODE
//   send_reset     {phone}                          -> {ok:true} always (never reveals whether the phone has an email)
//   confirm_reset  {phone, code, new_password}      -> {ok:true} | 400 INVALID_CODE
// Codes are stored only as sha256(user_id:code), live 10 minutes, die after 5 wrong tries;
// throttling and attempt counting happen atomically in SQL (_email_code_issue / _email_code_check).
import { createClient, SupabaseClient } from "npm:@supabase/supabase-js@2";
import nodemailer from "npm:nodemailer@6";
import { renderCodeEmail, type Purpose } from "./template.ts";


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


// ---------- helpers ----------
/** Normalizes with the SQL function public.normalize_phone; null when invalid. */
async function normalizePhone(sb: SupabaseClient, raw: unknown): Promise<string | null> {
  if (typeof raw !== "string" || raw.length > 40) return null;
  const { data, error } = await sb.rpc("normalize_phone", { p: raw });
  return error || typeof data !== "string" ? null : data;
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

/** True when SMTP (preferred) or Resend is configured. */
function mailConfigured(): boolean {
  const smtp = Deno.env.get("SMTP_HOST") && Deno.env.get("SMTP_USER") && Deno.env.get("SMTP_PASS");
  const resend = Deno.env.get("RESEND_API_KEY");
  return Boolean(Deno.env.get("EMAIL_FROM") && (smtp || resend));
}

/** Sends the branded code email via SMTP (e.g. Gmail, port 465) or Resend. */
async function sendMail(to: string, purpose: Purpose, code: string): Promise<{ ok: boolean; configured: boolean }> {
  if (!mailConfigured()) return { ok: false, configured: false };
  const from = Deno.env.get("EMAIL_FROM")!;
  const { subject, html, text } = renderCodeEmail(purpose, code);
  const host = Deno.env.get("SMTP_HOST");
  if (host) {
    try {
      const port = Number(Deno.env.get("SMTP_PORT") ?? "465");
      const transport = nodemailer.createTransport({
        host,
        port,
        secure: port === 465,
        auth: { user: Deno.env.get("SMTP_USER")!, pass: Deno.env.get("SMTP_PASS")! },
      });
      await transport.sendMail({ from, to, subject, html, text });
      return { ok: true, configured: true };
    } catch (e) {
      console.error("smtp send failed", (e as Error)?.name);
      return { ok: false, configured: true };
    }
  }
  const res = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: { Authorization: `Bearer ${Deno.env.get("RESEND_API_KEY")}`, "Content-Type": "application/json" },
    body: JSON.stringify({ from, to: [to], subject, html, text }),
  });
  if (!res.ok) console.error("resend failed", res.status);
  return { ok: res.ok, configured: true };
}

/** Atomic throttle + create (in SQL) + mail. */
async function issueCode(
  sb: SupabaseClient,
  userId: string,
  purpose: Purpose,
  email: string,
): Promise<"sent" | "throttled" | "not_configured" | "send_failed"> {
  if (!mailConfigured()) return "not_configured";
  const code = newCode();
  const { data: id, error } = await sb.rpc("_email_code_issue", {
    p_user: userId,
    p_purpose: purpose,
    p_email: email,
    p_code_hash: await hashCode(userId, code),
  });
  if (error) throw new Error("issue failed");
  if (!id) return "throttled";
  const sent = await sendMail(email, purpose, code);
  if (!sent.ok) {
    // a failed send must not eat the user's hourly quota
    await sb.from("email_codes").delete().eq("id", id);
    return "send_failed";
  }
  return "sent";
}

/** Atomic check in SQL: counts wrong tries, single use, 10 wrong / 24 h cap. */
async function checkCode(sb: SupabaseClient, userId: string, purpose: Purpose, code: unknown): Promise<boolean> {
  if (typeof code !== "string" || !/^[0-9]{6}$/.test(code)) return false;
  const { data, error } = await sb.rpc("_email_code_check", {
    p_user: userId,
    p_purpose: purpose,
    p_code_hash: await hashCode(userId, code),
  });
  if (error) throw new Error("check failed");
  return data === true;
}

/** The caller's id and synthetic email, from their JWT. */
async function caller(req: Request): Promise<{ id: string; email: string } | null> {
  const authz = req.headers.get("Authorization");
  if (!authz) return null;
  const c = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, {
    global: { headers: { Authorization: authz } },
    auth: { persistSession: false },
  });
  const { data, error } = await c.auth.getUser();
  return error || !data?.user?.email ? null : { id: data.user.id, email: data.user.email };
}

/** True when `password` is the caller's current password (checked by signing in with their login email). */
async function passwordOk(email: string, password: unknown): Promise<boolean> {
  if (typeof password !== "string" || !password || password.length > 200) return false;
  const c = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data, error } = await c.auth.signInWithPassword({ email, password });
  return !error && !!data?.session;
}

const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));
// EdgeRuntime.waitUntil keeps background work alive after the response is sent
declare const EdgeRuntime: { waitUntil(p: Promise<unknown>): void } | undefined;
const background = (p: Promise<unknown>) => {
  const safe = p.catch((e) => console.warn("background task failed", (e as Error)?.message));
  if (typeof EdgeRuntime !== "undefined") EdgeRuntime.waitUntil(safe);
};
const CONFIRM_RESET_MIN_MS = 400;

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
        const me = await caller(req);
        if (!me) return json({ error: "UNAUTHENTICATED" }, 401);
        if (!(await passwordOk(me.email, body.current_password))) return json({ error: "WRONG_PASSWORD" }, 401);
        const email = typeof body.email === "string" ? body.email.trim().toLowerCase() : "";
        if (!EMAIL_RE.test(email) || email.length > 254) return json({ error: "INVALID_EMAIL" }, 400);
        const r = await issueCode(sb, me.id, "verify", email);
        if (r === "not_configured") return json({ error: "EMAIL_NOT_CONFIGURED" }, 503);
        if (r === "throttled") return json({ error: "TOO_MANY_REQUESTS" }, 429);
        if (r === "send_failed") return json({ error: "SEND_FAILED" }, 502);
        return json({ ok: true });
      }

      case "confirm_verify": {
        const me = await caller(req);
        if (!me) return json({ error: "UNAUTHENTICATED" }, 401);
        if (typeof body.code !== "string" || !(await checkCode(sb, me.id, "verify", body.code))) {
          return json({ error: "INVALID_CODE" }, 400);
        }
        // the code row is already consumed; read the email it was issued for
        const { data: row } = await sb.from("email_codes").select("email")
          .eq("user_id", me.id).eq("purpose", "verify").not("consumed_at", "is", null)
          .order("consumed_at", { ascending: false }).limit(1).maybeSingle();
        if (!row?.email) return json({ error: "INVALID_CODE" }, 400);
        const { error } = await sb.from("profiles").update({ email: row.email, email_verified: true }).eq("id", me.id);
        if (error) {
          console.error("profile update failed", error.code);
          return json({ error: "UPDATE_FAILED" }, 500);
        }
        return json({ ok: true });
      }

      case "send_reset": {
        // identical, immediate reply for every input; the lookup/throttle/send runs in the background
        const phoneRaw = body.phone;
        background((async () => {
          const phone = await normalizePhone(sb, phoneRaw);
          if (!phone) return;
          const { data: p } = await sb.from("profiles").select("id, email, email_verified, is_blocked")
            .eq("phone", phone).maybeSingle();
          if (p && p.email && p.email_verified && !p.is_blocked) {
            const r = await issueCode(sb, p.id, "reset", p.email);
            if (r !== "sent") console.warn("send_reset not sent:", r);
          }
        })());
        return json({ ok: true });
      }

      case "confirm_reset": {
        // every path takes at least CONFIRM_RESET_MIN_MS so timing does not reveal which check failed
        const started = Date.now();
        const reply = async (res: Response) => {
          await sleep(Math.max(0, CONFIRM_RESET_MIN_MS - (Date.now() - started)));
          return res;
        };
        const invalid = () => reply(json({ error: "INVALID_CODE" }, 400));
        const password = body.new_password;
        if (typeof password !== "string" || password.length < 6 || password.length > 72) {
          return reply(json({ error: "WEAK_PASSWORD" }, 400));
        }
        const phone = await normalizePhone(sb, body.phone);
        if (!phone) return invalid();
        const { data: p } = await sb.from("profiles").select("id, email_verified, is_blocked")
          .eq("phone", phone).maybeSingle();
        if (!p || !p.email_verified || p.is_blocked) return invalid();
        if (!(await checkCode(sb, p.id, "reset", body.code))) return invalid();

        const { error: upErr } = await sb.auth.admin.updateUserById(p.id, { password });
        if (upErr) {
          console.error("updateUserById failed", upErr.status);
          return reply(json({ error: "RESET_FAILED" }, 500));
        }
        const { error: soErr } = await sb.rpc("_revoke_user_sessions", { p_user: p.id });
        if (soErr) console.warn("session revoke failed", soErr.code);
        await sb.from("profiles").update({ must_change_password: false }).eq("id", p.id);
        return reply(json({ ok: true }));
      }

      default:
        return json({ error: "UNKNOWN_ACTION" }, 400);
    }
  } catch (e) {
    console.error("email-code failed", (e as Error)?.message);
    return json({ error: "SERVER_ERROR" }, 500);
  }
});
