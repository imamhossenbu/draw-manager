// Run with: node --test supabase/functions/admin-reset-password/handler.test.ts
import { test } from "node:test";
import assert from "node:assert/strict";
import { handle, type Deps } from "./handler.ts";

const UID = "11111111-2222-3333-4444-555555555555";
const ORIGIN = "https://imamhossenbu.github.io";

function make(opts: { user?: boolean; checkErr?: unknown; updateErr?: unknown; finishErr?: unknown } = {}) {
  const calls = { rpc: [] as string[], update: 0 };
  const deps: Deps = {
    callerClient: () => ({
      auth: { getUser: async () => (opts.user === false ? { data: { user: null }, error: { message: "x" } } : { data: { user: { id: "a" } }, error: null }) },
      rpc: async (name: string) => {
        calls.rpc.push(name);
        const error = name === "admin_check_password_reset" ? opts.checkErr : opts.finishErr;
        return { data: null, error: error ?? null };
      },
    }),
    adminClient: () => ({
      auth: { admin: { updateUserById: async () => { calls.update++; return { error: opts.updateErr ?? null }; } } },
    }),
  };
  return { deps, calls };
}
const req = (body: unknown, headers: Record<string, string> = { Authorization: "Bearer t" }, method = "POST") =>
  new Request("http://x/", { method, headers: { Origin: ORIGIN, ...headers }, body: method === "POST" ? JSON.stringify(body) : undefined });

test("no Authorization -> 401", async () => {
  const r = await handle(req({ user_id: UID }, {}), make().deps);
  assert.equal(r.status, 401);
  assert.deepEqual(await r.json(), { error: "UNAUTHENTICATED" });
});

test("getUser failure -> 401", async () => {
  const r = await handle(req({ user_id: UID }), make({ user: false }).deps);
  assert.equal(r.status, 401);
});

test("bad user_id -> 400", async () => {
  const r = await handle(req({ user_id: "x" }), make().deps);
  assert.equal(r.status, 400);
  assert.deepEqual(await r.json(), { error: "BAD_REQUEST" });
});

test("check RPC hint -> 403 with hint, no update", async () => {
  const { deps, calls } = make({ checkErr: { hint: "ADMIN_TARGET" } });
  const r = await handle(req({ user_id: UID }), deps);
  assert.equal(r.status, 403);
  assert.deepEqual(await r.json(), { error: "ADMIN_TARGET" });
  assert.equal(calls.update, 0);
});

test("check RPC without hint -> 403 NO_PERMISSION", async () => {
  const r = await handle(req({ user_id: UID }), make({ checkErr: { message: "boom" } }).deps);
  assert.equal(r.status, 403);
  assert.deepEqual(await r.json(), { error: "NO_PERMISSION" });
});

test("success -> 200, 8-char password, finish once", async () => {
  const { deps, calls } = make();
  const r = await handle(req({ user_id: UID }), deps);
  assert.equal(r.status, 200);
  const b = await r.json();
  assert.match(b.temp_password, /^[A-HJ-NP-Z2-9]{8}$/);
  assert.equal(calls.update, 1);
  assert.deepEqual(calls.rpc, ["admin_check_password_reset", "admin_finish_password_reset"]);
});

test("update failure -> 500 RESET_FAILED, finish not called", async () => {
  const { deps, calls } = make({ updateErr: { status: 500 } });
  const r = await handle(req({ user_id: UID }), deps);
  assert.equal(r.status, 500);
  assert.deepEqual(await r.json(), { error: "RESET_FAILED" });
  assert.deepEqual(calls.rpc, ["admin_check_password_reset"]);
});

test("finish failure -> 500 RESET_FAILED without password", async () => {
  const r = await handle(req({ user_id: UID }), make({ finishErr: { message: "x" } }).deps);
  assert.equal(r.status, 500);
  assert.deepEqual(await r.json(), { error: "RESET_FAILED" });
});

test("finish failure logs the target user id but never the password", async (t) => {
  const log = t.mock.method(console, "error", () => {});
  const r = await handle(req({ user_id: UID }), make({ finishErr: { code: "P0001" } }).deps);
  assert.equal(r.status, 500);
  const logged = log.mock.calls.map((c) => c.arguments.join(" ")).join("\n");
  assert.ok(logged.includes(UID));
  assert.ok(!logged.includes("temp_password"));
});

test("CORS: allowed origin echoed, unknown falls back; OPTIONS ok", async () => {
  let r = await handle(req({ user_id: UID }, { Authorization: "Bearer t", Origin: "http://localhost:3000" }), make().deps);
  assert.equal(r.headers.get("Access-Control-Allow-Origin"), "http://localhost:3000");
  assert.equal(r.headers.get("Vary"), "Origin");
  r = await handle(req({ user_id: UID }, { Authorization: "Bearer t", Origin: "https://evil.example" }), make().deps);
  assert.equal(r.headers.get("Access-Control-Allow-Origin"), ORIGIN);
  r = await handle(req(null, {}, "OPTIONS"), make().deps);
  assert.equal(r.status, 200);
  assert.equal(r.headers.get("Access-Control-Allow-Methods"), "POST, OPTIONS");
});
