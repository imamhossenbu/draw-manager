// admin-reset-password logic, free of npm:/URL imports so it can be tested under node.
import { tempPassword } from "../_shared/temp_password.ts";

type RpcResult = { data?: unknown; error?: { hint?: string | null; code?: string } | null };

export interface CallerClient {
  auth: { getUser(): Promise<{ data: { user: { id: string } | null } | null; error: unknown }> };
  rpc(name: string, args?: Record<string, unknown>): PromiseLike<RpcResult>;
}
export interface AdminClient {
  auth: { admin: { updateUserById(id: string, attrs: { password: string }): Promise<{ error: unknown }> } };
}
export interface Deps {
  callerClient(authz: string): CallerClient;
  adminClient(): AdminClient;
}

const DEFAULT_ORIGIN = "https://imamhossenbu.github.io";
const ALLOWED_ORIGINS = [DEFAULT_ORIGIN, "http://localhost:3000"];
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

function corsFor(req: Request): Record<string, string> {
  const origin = req.headers.get("Origin") ?? "";
  return {
    "Access-Control-Allow-Origin": ALLOWED_ORIGINS.includes(origin) ? origin : DEFAULT_ORIGIN,
    "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Vary": "Origin",
  };
}

export async function handle(req: Request, deps: Deps): Promise<Response> {
  const cors = corsFor(req);
  const json = (body: unknown, status = 200) =>
    new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "METHOD_NOT_ALLOWED" }, 405);
  const authz = req.headers.get("Authorization");
  if (!authz) return json({ error: "UNAUTHENTICATED" }, 401);

  let userId: unknown;
  try {
    userId = (await req.json())?.user_id;
  } catch {
    return json({ error: "BAD_REQUEST" }, 400);
  }
  if (typeof userId !== "string" || !UUID.test(userId)) return json({ error: "BAD_REQUEST" }, 400);

  // caller-scoped: permission check and audit must run under the caller's JWT
  const caller = deps.callerClient(authz);
  const { data: me, error: meErr } = await caller.auth.getUser();
  if (meErr || !me?.user) return json({ error: "UNAUTHENTICATED" }, 401);

  const { error: chkErr } = await caller.rpc("admin_check_password_reset", { p_user: userId });
  if (chkErr) return json({ error: chkErr.hint || "NO_PERMISSION" }, 403);

  const password = tempPassword();
  const { error: upErr } = await deps.adminClient().auth.admin.updateUserById(userId, { password });
  if (upErr) {
    console.error("updateUserById failed");
    return json({ error: "RESET_FAILED" }, 500);
  }

  // re-checks, flags must_change_password, revokes sessions, audits (mandatory)
  const { error: finErr } = await caller.rpc("admin_finish_password_reset", { p_user: userId });
  if (finErr) {
    // the password is already set: leave a trace of whose account it was (never the password)
    console.error("admin_finish_password_reset failed after password was set, user", userId, finErr.code);
    return json({ error: "RESET_FAILED" }, 500);
  }
  return json({ temp_password: password });
}
