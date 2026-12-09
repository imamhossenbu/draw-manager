// send-push: turns new `notifications` rows into FCM pushes.
//
// Called only by the database (public._push via pg_net) with header x-push-secret.
// Deploy with JWT verification off; the shared secret is the guard:
//   supabase functions deploy send-push --no-verify-jwt
//   supabase secrets set PUSH_SECRET=<same as vault push_secret> \
//     FIREBASE_SERVICE_ACCOUNT_B64="$(base64 < service-account.json)"
//
// Body: {"kind":"notifications","ids":[uuid...]}
import { createClient, SupabaseClient } from "npm:@supabase/supabase-js@2";

type Push = {
  userId: string;
  title: string;
  body: string;
  data: Record<string, string>;
  tag?: string; // same tag replaces the earlier notification on Android
};

const db = (): SupabaseClient =>
  createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false },
  });

// ---------- Bangla text ----------
const DIGITS = "০১২৩৪৫৬৭৮৯";
/** 1234 -> "১২৩৪" */
const bn = (v: unknown): string => String(v ?? "").replace(/[0-9]/g, (d) => DIGITS[Number(d)]);

/** Bangla ordinal: ১ম ২য় ৩য় ৪র্থ ৫ম ৬ষ্ঠ, then ৭ম ... ৯ম ১০ম, ১১তম ... */
function ordinal(n: unknown): string {
  const k = Number(n);
  if (!Number.isFinite(k)) return bn(n);
  const special: Record<number, string> = { 1: "ম", 2: "য়", 3: "য়", 4: "র্থ", 5: "ম", 6: "ষ্ঠ", 7: "ম", 8: "ম", 9: "ম", 10: "ম" };
  return bn(k) + (special[k] ?? "তম");
}

type Row = { kind: string; data: Record<string, unknown> | null };

function textFor(row: Row): { title: string; body: string } {
  const d = row.data ?? {};
  const label = String(d.label ?? "");
  const committee = String(d.committee_name ?? "");
  const round = ordinal(d.round_number);
  const date = bn(d.scheduled_date);
  switch (row.kind) {
    case "join_request":
      return { title: "নতুন যোগদানের অনুরোধ", body: `${d.display_name ?? ""} · ${committee}` };
    case "join_approved":
      return { title: "অনুরোধ গৃহীত", body: `${committee}-এ আপনাকে যুক্ত করা হয়েছে` };
    case "join_rejected":
      return { title: "অনুরোধ গৃহীত হয়নি", body: `${committee}-এ যোগদানের অনুরোধ বাতিল হয়েছে` };
    case "payment_recorded":
      return { title: "কিস্তি জমা হয়েছে", body: `${label} · ${bn(d.amount)} ৳ · ${round} ড্র` };
    case "draw_result":
      return { title: `${round} ড্রয়ের ফল`, body: `${label} পেয়েছেন ${bn(d.pot)} ৳` };
    case "draw_excluded":
      return { title: "এই ড্রতে বাদ", body: `${label}-এর কিস্তি বাকি থাকায় চাকায় নেই` };
    case "draw_cancelled":
      return {
        title: `${round} ড্র বাতিল`,
        body: label ? `বাতিল: ${label}, কারণ: ${String(d.reason ?? "")}` : String(d.reason ?? committee),
      };
    case "date_changed":
      return { title: "ড্রয়ের তারিখ বদলেছে", body: `${round} ড্র এখন ${date}` };
    case "payout_given":
      return { title: "টাকা বুঝিয়ে দেওয়া হয়েছে", body: `${label} · ${bn(d.pot)} ৳` };
    case "reminder_due":
      return { title: "কিস্তি বাকি", body: `${label} · ড্র ${date}` };
    case "draw_today":
      return { title: "আজ ড্র", body: `${committee} · ${round} ড্র` };
    case "manager_changed":
      return { title: "ম্যানেজার বদলেছে", body: `${committee} · নতুন ম্যানেজার ${d.manager_name ?? ""}` };
    default:
      return { title: "Draw Manager", body: committee };
  }
}

Deno.serve(async (req) => {
  const secret = Deno.env.get("PUSH_SECRET");
  if (!secret || req.headers.get("x-push-secret") !== secret) {
    return new Response("forbidden", { status: 403 });
  }
  let payload: { kind?: string; ids?: string[] };
  try {
    payload = await req.json();
  } catch {
    return new Response("bad json", { status: 400 });
  }
  const sb = db();
  let stage = "load";
  try {
    const pushes = payload.kind === "notifications" && Array.isArray(payload.ids)
      ? await notificationPushes(sb, payload.ids)
      : [];
    stage = "deliver";
    const sent = await deliver(sb, pushes);
    return Response.json({ pushes: pushes.length, sent });
  } catch (e) {
    // the reply lands in net._http_response: name the stage, never echo key material
    console.error("send-push failed at", stage, e);
    return Response.json({ error: stage, name: (e as Error)?.name ?? "Error" }, { status: 500 });
  }
});

/** The service account JSON, from FIREBASE_SERVICE_ACCOUNT_B64 (preferred) or FIREBASE_SERVICE_ACCOUNT. */
function serviceAccount(): { project_id: string; client_email: string; private_key: string } | null {
  const b64 = Deno.env.get("FIREBASE_SERVICE_ACCOUNT_B64");
  const raw = b64 ? new TextDecoder().decode(Uint8Array.from(atob(b64.replace(/\s+/g, "")), (c) => c.charCodeAt(0)))
    : Deno.env.get("FIREBASE_SERVICE_ACCOUNT");
  if (!raw) return null;
  try {
    return JSON.parse(raw);
  } catch {
    throw new Error("service account is not valid JSON");
  }
}

async function notificationPushes(sb: SupabaseClient, ids: string[]): Promise<Push[]> {
  // every id is processed; the lookups run in chunks of 500 to keep the query small
  const rows: { id: string; user_id: string; committee_id: string | null; kind: string; data: Record<string, unknown> | null; read_at: string | null }[] = [];
  for (let i = 0; i < ids.length; i += 500) {
    const { data, error } = await sb.from("notifications")
      .select("id, user_id, committee_id, kind, data, read_at")
      .in("id", ids.slice(i, i + 500));
    if (error) throw new Error(`notifications select failed: ${error.message}`);
    rows.push(...(data ?? []));
  }
  return rows
    .filter((r) => !r.read_at)
    .map((r) => ({
      userId: r.user_id as string,
      ...textFor(r),
      data: {
        ...Object.fromEntries(Object.entries(r.data ?? {}).map(([k, v]) => [k, String(v)])),
        notification_id: r.id,
        kind: r.kind,
        committee_id: r.committee_id ?? "",
      },
    }));
}

async function deliver(sb: SupabaseClient, pushes: Push[]): Promise<number> {
  if (!pushes.length) return 0;
  const sa = serviceAccount();
  if (!sa?.private_key) {
    console.warn("service account not set; skipping", pushes.length, "pushes");
    return 0;
  }
  const users = [...new Set(pushes.map((p) => p.userId))];
  const { data: tokens } = await sb.from("device_tokens").select("token, user_id, platform").in("user_id", users);
  if (!tokens?.length) return 0;

  const access = await googleToken(sa);
  const url = `https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`;
  const dead: string[] = [];
  let sent = 0;
  const jobs = pushes.flatMap((p) =>
    tokens.filter((t) => t.user_id === p.userId).map((t) => ({ p, t }))
  );
  // small batches keep us well inside FCM rate limits
  for (let i = 0; i < jobs.length; i += 20) {
    await Promise.all(jobs.slice(i, i + 20).map(async ({ p, t }) => {
      const res = await fetch(url, {
        method: "POST",
        headers: { Authorization: `Bearer ${access}`, "Content-Type": "application/json" },
        body: JSON.stringify({
          message: {
            token: t.token,
            notification: { title: p.title, body: p.body },
            data: p.data,
            android: { priority: "high", notification: { tag: p.tag, channel_id: "general" } },
            apns: { payload: { aps: { sound: "default", "thread-id": p.tag ?? p.data.kind } } },
          },
        }),
      });
      if (res.ok) {
        sent++;
        return;
      }
      const err = await res.text();
      // only drop the token when FCM says the token itself is bad, not the payload
      if (err.includes("UNREGISTERED") || err.includes("NOT_FOUND")) {
        dead.push(t.token);
      } else {
        console.error("fcm", res.status, err.slice(0, 300));
      }
    }));
  }
  if (dead.length) await sb.from("device_tokens").delete().in("token", dead);
  return sent;
}

// ---------- Google OAuth for the service account (cached per instance) ----------
let cached: { token: string; exp: number } | null = null;

async function googleToken(sa: { client_email: string; private_key: string }): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (cached && cached.exp - 60 > now) return cached.token;
  const enc = (o: unknown) => b64url(new TextEncoder().encode(JSON.stringify(o)));
  const unsigned = `${enc({ alg: "RS256", typ: "JWT" })}.${
    enc({
      iss: sa.client_email,
      scope: "https://www.googleapis.com/auth/firebase.messaging",
      aud: "https://oauth2.googleapis.com/token",
      iat: now,
      exp: now + 3600,
    })
  }`;
  const pem = sa.private_key.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const key = await crypto.subtle.importKey(
    "pkcs8",
    Uint8Array.from(atob(pem), (c) => c.charCodeAt(0)),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const sig = new Uint8Array(await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(unsigned)));
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: `${unsigned}.${b64url(sig)}`,
    }),
  });
  const j = await res.json();
  if (!j.access_token) throw new Error(`google oauth failed: ${JSON.stringify(j).slice(0, 200)}`);
  cached = { token: j.access_token, exp: now + (j.expires_in ?? 3600) };
  return cached.token;
}

function b64url(bytes: Uint8Array): string {
  let s = "";
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}
