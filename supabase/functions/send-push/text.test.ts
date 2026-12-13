// Push copy tests. Run with either:
//   node --test supabase/functions/send-push/text.test.ts   (Node 23+, type stripping)
//   deno test supabase/functions/send-push/text.test.ts
import { test } from "node:test";
import assert from "node:assert/strict";
import { textFor } from "./text.ts";

test("per_draw payment_recorded is unchanged", () => {
  const t = textFor({ kind: "payment_recorded", data: { committee_name: "ক", round_number: 2, label: "রহিম", amount: 500 } });
  assert.deepEqual(t, { title: "কিস্তি জমা হয়েছে", body: "রহিম · ৫০০ ৳ · ২য় ড্র" });
});

test("daily payment_recorded over a range in one month", () => {
  const t = textFor({
    kind: "payment_recorded",
    data: { committee_name: "ক", label: "রহিম", amount: 700, from_day: "2026-12-01", to_day: "2026-12-07", days: 7 },
  });
  assert.deepEqual(t, { title: "কিস্তি জমা হয়েছে", body: "রহিম · ১–৭ ডিসেম্বরের কিস্তি (৭০০ ৳) জমা হয়েছে" });
});

test("daily payment_recorded for a single day", () => {
  const t = textFor({
    kind: "payment_recorded",
    data: { label: "রহিম", amount: 100, from_day: "2026-12-05", to_day: "2026-12-05", days: 1 },
  });
  assert.equal(t.body, "রহিম · ৫ ডিসেম্বরের কিস্তি (১০০ ৳) জমা হয়েছে");
});

test("daily payment_recorded across months", () => {
  const t = textFor({
    kind: "payment_recorded",
    data: { label: "রহিম", amount: 600, from_day: "2026-11-28", to_day: "2026-12-03", days: 6 },
  });
  assert.equal(t.body, "রহিম · ২৮ নভেম্বর–৩ ডিসেম্বরের কিস্তি (৬০০ ৳) জমা হয়েছে");
});

test("per_draw reminder_due is unchanged", () => {
  const t = textFor({ kind: "reminder_due", data: { label: "রহিম", amount: 500, scheduled_date: "2026-12-10", round_number: 1 } });
  assert.deepEqual(t, { title: "কিস্তি বাকি", body: "রহিম · ড্র ২০২৬-১২-১০" });
});

test("daily reminder_due counts days and shows installment x days", () => {
  const t = textFor({
    kind: "reminder_due",
    data: { label: "রহিম", amount: 100, scheduled_date: "2026-12-10", round_number: 1, days: 3 },
  });
  assert.deepEqual(t, { title: "কিস্তি বাকি", body: "রহিম · ১ম ড্রয়ের ৩ দিনের কিস্তি বাকি (৩০০ ৳)" });
});

test("pot_changed names the round and the new pot", () => {
  const t = textFor({ kind: "pot_changed", data: { committee_name: "সঞ্চয়", round_number: 3, pot: 12000 } });
  assert.deepEqual(t, { title: "ড্রয়ের টাকা বদলেছে", body: "সঞ্চয় · ৩য় ড্রয়ে বিজয়ী পাবে ১২০০০ ৳" });
});

test("broadcast uses its own title and body", () => {
  assert.deepEqual(textFor({ kind: "broadcast", data: { title: "ঘোষণা", body: "ছোট বার্তা" } }), { title: "ঘোষণা", body: "ছোট বার্তা" });
});

test("broadcast body over 178 characters is cut and ends with an ellipsis", () => {
  const t = textFor({ kind: "broadcast", data: { title: "ঘোষণা", body: "x".repeat(300) } });
  assert.equal(t.title, "ঘোষণা");
  assert.equal(t.body.length, 179);
  assert.ok(t.body.endsWith("…"));
  assert.equal(textFor({ kind: "broadcast", data: { title: "ক", body: "y".repeat(178) } }).body.length, 178);
});
