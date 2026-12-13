// Push title and body for a notifications row, in Bangla. Pure (no Deno APIs) so it can be tested
// with `node --test` or `deno test` (see text.test.ts).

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

const MONTHS = [
  "জানুয়ারি", "ফেব্রুয়ারি", "মার্চ", "এপ্রিল", "মে", "জুন",
  "জুলাই", "আগস্ট", "সেপ্টেম্বর", "অক্টোবর", "নভেম্বর", "ডিসেম্বর",
];
/** Genitive ("of December") forms, same order as MONTHS. */
const MONTHS_OF = [
  "জানুয়ারির", "ফেব্রুয়ারির", "মার্চের", "এপ্রিলের", "মের", "জুনের",
  "জুলাইয়ের", "আগস্টের", "সেপ্টেম্বরের", "অক্টোবরের", "নভেম্বরের", "ডিসেম্বরের",
];

/** "2026-12-01".."2026-12-07" -> "১–৭ ডিসেম্বরের"; one day -> "৫ ডিসেম্বরের"; across months -> "২৮ নভেম্বর–৩ ডিসেম্বরের". */
function dayRangeOf(from: unknown, to: unknown): string {
  const parse = (v: unknown) => {
    const m = /^(\d{4})-(\d{2})-(\d{2})/.exec(String(v ?? ""));
    return m ? { y: m[1], mo: Number(m[2]) - 1, d: Number(m[3]) } : null;
  };
  const a = parse(from), b = parse(to ?? from);
  if (!a || !b) return bn(from);
  if (a.y === b.y && a.mo === b.mo) {
    return a.d === b.d ? `${bn(a.d)} ${MONTHS_OF[a.mo]}` : `${bn(a.d)}–${bn(b.d)} ${MONTHS_OF[a.mo]}`;
  }
  return `${bn(a.d)} ${MONTHS[a.mo]}–${bn(b.d)} ${MONTHS_OF[b.mo]}`;
}

export type Row = { kind: string; data: Record<string, unknown> | null };

export function textFor(row: Row): { title: string; body: string } {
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
      // daily: one push for a share's days {from_day, to_day, days, amount = total}
      if (d.from_day != null) {
        return {
          title: "কিস্তি জমা হয়েছে",
          body: `${label} · ${dayRangeOf(d.from_day, d.to_day)} কিস্তি (${bn(d.amount)} ৳) জমা হয়েছে`,
        };
      }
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
    case "pot_changed":
      return { title: "ড্রয়ের টাকা বদলেছে", body: `${committee} · ${round} ড্রয়ে বিজয়ী পাবে ${bn(d.pot)} ৳` };
    case "payout_given":
      return { title: "টাকা বুঝিয়ে দেওয়া হয়েছে", body: `${label} · ${bn(d.pot)} ৳` };
    case "reminder_due": {
      // daily: {days} unpaid days; amount is the per-day installment, so the money shown is installment × days
      if (d.days != null) {
        const due = Number(d.amount) * Number(d.days);
        const money = Number.isFinite(due) && due > 0 ? ` (${bn(due)} ৳)` : "";
        return { title: "কিস্তি বাকি", body: `${label} · ${round} ড্রয়ের ${bn(d.days)} দিনের কিস্তি বাকি${money}` };
      }
      return { title: "কিস্তি বাকি", body: `${label} · ড্র ${date}` };
    }
    case "draw_today":
      return { title: "আজ ড্র", body: `${committee} · ${round} ড্র` };
    case "manager_changed":
      return { title: "ম্যানেজার বদলেছে", body: `${committee} · নতুন ম্যানেজার ${d.manager_name ?? ""}` };
    case "broadcast": {
      // admin announcement: the admin's own words; a long body is cut so the push stays readable
      const body = String(d.body ?? "");
      return { title: String(d.title ?? ""), body: body.length > 178 ? body.slice(0, 178) + "…" : body };
    }
    default:
      return { title: "Draw Manager", body: committee };
  }
}
