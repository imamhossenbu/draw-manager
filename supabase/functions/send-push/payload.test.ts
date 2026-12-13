// Run with: node --test supabase/functions/send-push/payload.test.ts   (Node 23+) or deno test
import { test } from "node:test";
import assert from "node:assert/strict";
import { pushData } from "./payload.ts";
import { textFor } from "./text.ts";

test("a 1000-char Bangla broadcast stays far under the 4096-byte FCM limit", () => {
  const row = {
    id: "00000000-0000-0000-0000-000000000001",
    committee_id: null,
    kind: "broadcast",
    data: { title: "ঘোষণা".repeat(40), body: "আসসালামু আলাইকুম ".repeat(100).slice(0, 1000) },
  };
  const { title, body } = textFor(row);
  const msg = {
    message: {
      token: "x".repeat(163),
      notification: { title, body },
      data: pushData(row),
      android: { priority: "high", notification: { tag: undefined, channel_id: "general" } },
      apns: { payload: { aps: { sound: "default", "thread-id": "broadcast" } } },
    },
  };
  assert.ok(new TextEncoder().encode(JSON.stringify(msg)).length < 4096);
  assert.deepEqual(pushData(row), { notification_id: row.id, kind: "broadcast", committee_id: "" });
});

test("other kinds keep their data keys, stringified", () => {
  const d = pushData({ id: "n1", committee_id: "c1", kind: "payment_recorded", data: { amount: 500, label: "ক" } });
  assert.deepEqual(d, { amount: "500", label: "ক", notification_id: "n1", kind: "payment_recorded", committee_id: "c1" });
});
