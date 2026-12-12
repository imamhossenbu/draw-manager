# দৈনিক কিস্তির কমিটি — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** কমিটি খোলার সময় "দৈনিক কিস্তি" বাছা যাবে। দৈনিক কমিটিতে প্রতিটা নামের প্রতিদিনের কিস্তির হিসাব থাকবে। প্রতি ড্রয়ের টাকা নির্দিষ্ট, ড্র হবে তারিখ ধরে। এখনকার "প্রতি ড্রয়ে একবার" কমিটি একটুও বদলাবে না।

**Architecture:**
- Server: একটা নতুন migration `20261212000100_daily_kisti.sql`।
  - `committees`-এ দুটো নতুন ঘর: `kisti_mode`, `draw_amount`।
  - `payments`-এ একটা নতুন ঘর: `for_date`।
  - নতুন RPC, আর যোগ্যতা, তারিখ বদল ও reminder-এর দৈনিক শাখা।
  - pgTAP test (`supabase/tests/14_daily.sql`) migration-টা নিজের rollback-হওয়া transaction-এর ভেতরে `\ir` করে চালায়। তাই লাইভ ডাটাবেসে কিছু না বদলেই TDD করা যায়।
- App: model আর repository-তে দৈনিক ঘর যোগ হবে। তারপর বদলাবে কমিটি খোলার পাতা, শুরুর নিশ্চিত-পাতা, কিস্তি ট্যাবের দৈনিক রূপ, আর ড্র ট্যাবের জমার অগ্রগতি ও "টাকা বদলান"।

**Tech Stack:** Supabase Postgres (plpgsql, pgTAP-ধাঁচের `pg_temp.ok/fails` helper), Flutter + Riverpod + go_router + easy_localization।

**Spec:** [docs/superpowers/specs/2026-12-12-daily-kisti-design.md](../specs/2026-12-12-daily-kisti-design.md) (মালিক অনুমোদন করেছেন ২০২৬-১২-১২)। মূল design: [2026-12-09-draw-manager-design.md](../specs/2026-12-09-draw-manager-design.md)।

## Global Constraints

**এখনকার কমিটি**
- `per_draw` কমিটির কোনো আচরণ, RPC-র ফল বা test বদলাবে না।
- এখনকার `supabase/tests/*.sql` সব সবুজ থাকবে। App-এর সব test সবুজ থাকবে।

**নতুন ঘর আর হিসাব**
- `committees.kisti_mode` text, মান `'per_draw'` (default) বা `'daily'`।
- `committees.draw_amount` int, শুধু daily কমিটিতে লাগবে, > 0।
- দৈনিক কমিটিতে `installment` = প্রতি নাম প্রতি দিনের টাকা।
- মেয়াদ:
  - ১ম ড্র = শুরুর দিন (Asia/Dhaka) থেকে ১ম ড্রয়ের `scheduled_date` পর্যন্ত, দুই দিনই ধরে।
  - পরের প্রতিটা ড্র = আগের ড্রয়ের `scheduled_date + 1` থেকে নিজের `scheduled_date` পর্যন্ত।
  - মেয়াদ সবসময় `scheduled_date` ধরে, আসলে কবে ড্র হলো সেটা ধরে না।
- দৈনিক কমিটিতে `rounds.pot` = শুরুতে `draw_amount`। শুধু `set_round_pot` দিয়ে বদলায়, তারিখ বদলালে বদলায় না।
- যোগ্যতা (দৈনিক): মেয়াদের প্রতিটা দিন, ড্রয়ের দিনসহ, দেওয়া থাকতে হবে। নইলে নামটা unpaid। `exclude` নিয়মে বাদ যাবে, `warn` নিয়মে লাল চিহ্ন আর বাকি দিনের সংখ্যা দেখাবে।
- জমা:
  - `collected` = এই মেয়াদের দৈনিক কিস্তির টাকার যোগফল + `carry`।
  - `carry` = max(0, আগের সব মেয়াদের জমা − আগের সব ড্রয়ের pot)।

**নতুন hint code আর push**
- নতুন hint code ঠিক এই চারটা: `FIRST_DRAW_BEFORE_START`, `DATE_OUT_OF_ORDER`, `DAY_OUT_OF_RANGE`, `WRONG_KISTI_MODE`। প্রতিটা `hintCodes`-এ আর `assets/translations/{bn,en}.json`-এর `errors.*`-এ যোগ হবে। এর বাইরে আর কোনো নতুন code না।
- নতুন notification kind: `pot_changed`। Push tap করলে ড্র tab খুলবে (`tabForPushKind` → 2)।

**App-এর নিয়ম**
- stock Flutter UI চলবে না (`test/no_stock_widgets_test.dart`)। রং শুধু `context.palette` থেকে।
- Motion `lib/core/motion.dart`-এর token দিয়ে। লেখা শুধু translation file-এ। Server error সবসময় `friendlyError()` দিয়ে।
- "আজ" = `dhakaToday(DateTime.now().toUtc())`। তারিখ RPC-তে যাবে `yyyy-MM-dd` আকারে।
- টাকা দেখানো হবে `money()` দিয়ে, অঙ্ক `bnDigits` দিয়ে।
- লেখার সব বোতাম শুধু ম্যানেজার দেখবে, আর কমিটি block হলে কেউই দেখবে না।

**Test, commit, লাইভ**
- App test কখনো live backend ডাকবে না।
- DB test `scripts/db-test.sh` দিয়ে চলে। প্রতিটা ফাইল rollback হয়।
- লাইভ Supabase-এ migration চালানো (`scripts/db-migrate.sh`) শুধু Task 4-এ, **মালিকের অনুমতির পরে**।
- প্রতিটা task শেষে `flutter analyze` পরিষ্কার আর `flutter test` সবুজ থাকবে। Server task-এ `scripts/db-test.sh` সবুজ থাকবে।
- Commit message-এর শেষে `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`।

## Review Focus

1. **মাসের শেষ আর লিপ ইয়ার:** `monthly_day` 31 হলে ফেব্রুয়ারিতে ড্র হয় 28/29 তারিখে। তখন মেয়াদ গোনা যেন ঠিক থাকে, কোনো দিন যেন বাদ না পড়ে বা দুবার না গোনা হয়। → Task 1-এর test।
2. **তারিখ বদলের পরে কিস্তি সরানো:** তারিখ বদলালে আগে লেখা কিস্তি যেন সঠিক ড্রয়ে চলে যায়। ড্র হয়ে যাওয়া মেয়াদের একটা কিস্তিও যেন না নড়ে। → Task 3-এর test।
3. **একসাথে অনেক দিন:** কয়েক দিনের range-এর মধ্যে কিছু দিন আগেই দেওয়া থাকলে সেগুলো বাদ যাবে, বাকিগুলো লেখা হবে, আর push যাবে একটাই। → Task 2-এর test।
4. **ভুল ধরনের কমিটিতে পুরনো RPC:** দৈনিক কমিটিতে `record_payment` বা `record_payments_bulk` ডাকলে `WRONG_KISTI_MODE`। আবার per_draw কমিটিতে দৈনিক RPC ডাকলেও `WRONG_KISTI_MODE`। → Task 2-এর test।
5. **App-এ দিন বাছাই:** ঢাকায় মাঝরাতের কাছাকাছি সময়েও "আজ" যেন ঢাকার তারিখই ধরে। শুরুর আগের দিনে আর শেষ ড্রয়ের পরের দিনে যাওয়া যাবে না। → Task 7-এর test।

---

## Server

> সব server task একই migration ফাইল আর একই test ফাইলে কাজ করে।
> - `supabase/migrations/20261212000100_daily_kisti.sql` বারবার চালানো যায় এমন (idempotent) হতে হবে: `add column if not exists`, `create or replace`, `drop function if exists`। তাহলে Task 4-এ লাইভে চালানোর পরেও test ফাইলের `\ir` ক্ষতি করে না।
> - `supabase/tests/14_daily.sql` শুরু হয় `\ir _helpers.sql`, তারপর `\ir ../migrations/20261212000100_daily_kisti.sql` দিয়ে। শেষ হয় `rollback;` দিয়ে।
> - এখনকার test ফাইলগুলো লাইভ ডাটাবেসে চলে, তাতে নতুন migration থাকে না। তাই প্রতিটা server task শেষে `scripts/db-test.sh` দিয়ে পুরো suite চালাতে হবে। নিজের ফাইল (14) সবুজ থাকবে, আর পুরনোগুলোও সবুজ থাকবে।

### Task 1: Schema, কমিটি খোলা আর শুরু, মেয়াদের helper

**Files:**
- Create: `supabase/migrations/20261212000100_daily_kisti.sql`
- Create: `supabase/tests/14_daily.sql`

**Interfaces:**
- Produces:
  - **Schema বদল:**
    - `committees.kisti_mode text not null default 'per_draw' check (kisti_mode in ('per_draw','daily'))`
    - `committees.draw_amount int check (draw_amount > 0)`, সাথে check: `kisti_mode <> 'daily' or draw_amount is not null`
    - `payments.for_date date`, সাথে check: `(for_date is null) = (committee kisti_mode = 'per_draw')`। এটা trigger বা RPC দিয়ে রক্ষা করা হবে, কারণ check constraint অন্য table দেখতে পারে না।
    - `payments`-এ `unique (round_id, share_id)` সরিয়ে দুটো partial unique index: `(round_id, share_id) where for_date is null` আর `(share_id, for_date) where for_date is not null`।
    - `payment_log.for_date date`। `_payments_log()` (সর্বশেষ সংস্করণ `20261209001100_final_fixes.sql:40`) `for_date` লিখবে।
    - `payments_public` view-এ `for_date` যোগ হবে। সর্বশেষ সংস্করণ `20261209000910_rls_fixes.sql:19`, বাকি সব আগের মতো।
    - notifications-এর `kind` check-এ `'pot_changed'` যোগ হবে।
  - **কমিটি খোলা:** `create_committee(p_name text, p_installment int, p_cadence cadence_kind, p_cadence_value int, p_first_draw date, p_unpaid_rule unpaid_rule, p_kisti_mode text default 'per_draw', p_draw_amount int default null) returns uuid`।
    - পুরনো ৬-parameter সংস্করণ `drop` করতে হবে, যাতে একই নামে দুটো function না থাকে।
    - daily হলে `p_draw_amount` না দিলে বা ≤ 0 দিলে error, hint `INVALID_AMOUNT`।
  - **কমিটি শুরু:** `start_committee(p_committee uuid, p_first_draw date default null) returns int`।
    - পুরনো সংস্করণ `drop` করতে হবে।
    - `p_first_draw` দিলে আগে `first_draw_date` বদলাবে।
    - daily কমিটিতে:
      - `first_draw_date < dhaka_today` হলে error, hint `FIRST_DRAW_BEFORE_START`।
      - প্রতিটা ড্রয়ের `pot = draw_amount`।
    - per_draw কমিটিতে আচরণ আগের মতো।
  - **নতুন helper:**
    - `_dhaka_today() returns date` = `(now() at time zone 'Asia/Dhaka')::date`।
    - `_round_period(p_round uuid) returns table(from_day date, to_day date)`: মেয়াদের নিয়ম Global Constraints-এ লেখা। ১ম ড্রয়ের শুরু = `(started_at at time zone 'Asia/Dhaka')::date`।
    - `_round_for_day(p_committee uuid, p_day date) returns uuid`: যে ড্রয়ের মেয়াদে দিনটা পড়ে সেটা। মেয়াদের বাইরে হলে `null`।

- [ ] **Step 1: Failing test, ফাইল `14_daily.sql`।** পুরনো `04_payments.sql`-এর setup ধাঁচে লিখতে হবে, `pg_temp.ok` আর `pg_temp.fails` দিয়ে।
  - একটা daily কমিটি তৈরি হবে: `installment` 100, `draw_amount` 10000, `every_n_days` 10, ১ম ড্র = আজ + 9, নাম ৩টা। তারপর start।
    - সব ড্রয়ের `pot = 10000`।
    - ১ম ড্রয়ের মেয়াদ = (আজ, আজ + 9)।
    - ২য় ড্রয়ের মেয়াদ = (আজ + 10, আজ + 19)।
  - `_round_for_day(c, আজ + 10)` = ২য় ড্র। `_round_for_day(c, আজ − 1)` = `null`।
  - একটা `monthly_day` 31-এর daily কমিটি, ১ম ড্র ২০২৭-০১-৩১। started_at ঠিক করতে হবে db owner হিসেবে। ২য় ড্রয়ের মেয়াদ = (২০২৭-০২-০১, ২০২৭-০২-২৮), ৩য় ড্রয়ের = (২০২৭-০৩-০১, ২০২৭-০৩-৩১)।
  - daily কমিটিতে `draw_amount` ছাড়া `create_committee` → `INVALID_AMOUNT`।
  - `start_committee(c, আজ − 1)` → `FIRST_DRAW_BEFORE_START`। `start_committee(c, আজ + 5)` করলে `first_draw_date` বদলে যায়।
  - একটা per_draw কমিটি পুরনো parameter দিয়ে তৈরি করা যায়। শুরু হলে `pot = installment × নাম`।
- [ ] **Step 2:** `scripts/db-test.sh` চালান। 14 নম্বর ফাইল FAIL হবে, কারণ function নেই।
- [ ] **Step 3:** উপরের Interfaces অনুযায়ী migration লিখুন।
- [ ] **Step 4:** `scripts/db-test.sh` চালান। সব ফাইল সবুজ হবে।
- [ ] **Step 5: Commit:** `feat(db): daily kisti committees — mode, draw amount, periods`

### Task 2: দৈনিক কিস্তি লেখা

**Files:**
- Modify: `supabase/migrations/20261212000100_daily_kisti.sql`, `supabase/tests/14_daily.sql`

**Interfaces:**
- Consumes: `_round_for_day`, `_round_period`, `_dhaka_today` (Task 1)।
- Produces:
  - `record_payment_days(p_share uuid, p_from date, p_to date, p_paid_on date, p_method text, p_txn text default null, p_note text default null) returns int`
    - এক নামের কয়েক দিনের কিস্তি লেখে।
    - আগে দেওয়া দিনগুলো বাদ দেয়। ফেরত দেয় কয়টা নতুন লেখা হলো।
    - প্রতিটা সারিতে `round_id = _round_for_day(...)`।
  - `record_day_bulk(p_committee uuid, p_day date, p_shares uuid[], p_paid_on date, p_method text) returns int`
    - একটা দিনের অনেক নামের কিস্তি লেখে, আগে দেওয়া থাকলে বাদ দেয়।
  - **যাচাই:**
    - দুটো RPC-ই `_payment_guard` (manager, running, method, paid_on) চালাবে।
    - দিন বা range শুরুর দিন আর শেষ ড্রয়ের `scheduled_date`-এর বাইরে হলে → `DAY_OUT_OF_RANGE`।
    - `p_from > p_to` হলে → `DAY_OUT_OF_RANGE`।
    - per_draw কমিটিতে ডাকলে → `WRONG_KISTI_MODE`।
  - **পুরনো RPC:** `record_payment` আর `record_payments_bulk` daily কমিটিতে ডাকলে → `WRONG_KISTI_MODE`। per_draw-এ আচরণ আগের মতো।
  - `update_payment` / `delete_payment` আগের মতোই থাকবে, কারণ এরা row-এর `round_id` দেখে ড্র হয়েছে কিনা যাচাই করে।
  - **Push:**
    - `_tg_payment_notify` (সর্বশেষ সংস্করণ `20261209000710_notify_guards.sql:24`) `for_date is not null` হলে কিছু করবে না।
    - দৈনিক RPC দুটো নিজেরাই প্রতিটা নামের মালিকের জন্য **একটা** `payment_recorded` notification লিখবে। data: `committee_name, label, amount (মোট), from_day, to_day, days`।

- [ ] **Step 1: Failing test।**
  - ৩ দিনের range-এ ২ দিনের কিস্তি লেখা হলো → ফেরত 2।
  - তারপর পুরো range আবার → ফেরত 1, আর ওই নামের মালিকের নতুন notification ঠিক ১টা।
  - মেয়াদ পার হওয়া range (১ম ড্রয়ের শেষ দিন থেকে ২য় ড্রয়ের ১ম দিন) লিখলে দুটো সারির `round_id` আলাদা।
  - `record_day_bulk`-এ ৩টা নাম, যার একজন আগেই দিয়েছে → ফেরত 2।
  - শুরুর আগের দিন → `DAY_OUT_OF_RANGE`। শেষ ড্রয়ের পরের দিন → `DAY_OUT_OF_RANGE`।
  - daily কমিটিতে `record_payment` → `WRONG_KISTI_MODE`। per_draw কমিটিতে `record_payment_days` → `WRONG_KISTI_MODE`।
  - ম্যানেজার না হলে → `NOT_MANAGER`।
  - ড্র হয়ে যাওয়া মেয়াদের দিনের নতুন কিস্তি লেখা যায়। কিন্তু সেটা `delete_payment` করলে → `ROUND_DRAWN`।
- [ ] **Step 2:** `scripts/db-test.sh` চালান। FAIL হবে।
- [ ] **Step 3:** Implement করুন।
- [ ] **Step 4:** `scripts/db-test.sh` চালান। সব সবুজ হবে।
- [ ] **Step 5: Commit:** `feat(db): record daily instalments by day and range`

### Task 3: যোগ্যতা, জমা, টাকা বদল, তারিখ বদল, reminder

**Files:**
- Modify: `supabase/migrations/20261212000100_daily_kisti.sql`, `supabase/tests/14_daily.sql`

**Interfaces:**
- Consumes: Task 1 আর Task 2-এর helper আর RPC।
- Produces:
  - **যোগ্যতা:** `_eligible_shares(p_round)` (`20261209000500_draw.sql:24`) daily হলে unpaid মানে মেয়াদে কোনো দিন বাকি। ড্রয়ের অন্য নিয়ম (আগে জেতা নাম বাদ, POOL_SHRUNK) অপরিবর্তিত থাকবে।
  - **`draw_preview(p_round)`:** return type বদলে `table(share_id uuid, label text, eligible boolean, unpaid boolean, unpaid_days int)`।
    - পুরনোটা `drop` করে নতুন তৈরি করতে হবে।
    - per_draw-এ `unpaid_days` = unpaid হলে 1, নইলে 0।
    - daily-তে `unpaid_days` = মেয়াদে বাকি দিনের সংখ্যা।
  - **`round_collected(p_round uuid) returns table(collected int, carry int, pot int)`:**
    - committee member পড়তে পারবে।
    - per_draw-এ `collected` = ওই ড্রয়ের কিস্তির যোগফল, `carry` = 0।
    - হিসাবের নিয়ম Global Constraints-এ লেখা।
  - **`set_round_pot(p_round uuid, p_amount int) returns void`:**
    - শুধু ম্যানেজার, শুধু `upcoming` ড্র, `p_amount > 0` (নইলে `INVALID_AMOUNT`)।
    - per_draw কমিটিতে → `WRONG_KISTI_MODE`।
    - সব approved app-সদস্য `pot_changed` notification পাবে। data: `committee_name, round_number, pot`।
  - **`set_round_date`** (`20261209000300_rounds.sql`): daily কমিটিতে শুধু:
    - `p_date >= _dhaka_today()`। আর আগের ড্র থাকলে `p_date > আগের ড্রয়ের scheduled_date`, পরের ড্র থাকলে `p_date < পরের ড্রয়ের scheduled_date`। না মানলে → `DATE_OUT_OF_ORDER`।
    - একই transaction-এ এই ড্র আর পরের ড্রয়ের মেয়াদের দৈনিক কিস্তির `round_id` আবার বসাবে।
    - per_draw-এ আচরণ আগের মতো।
  - **`_send_reminders(p_today)`** (`20261209000700_notifications.sql:203`):
    - daily কমিটিতে `reminder_due` যাবে শুধু `scheduled_date in (p_today, p_today + 1)` হলে, আর শুধু তাদের যাদের মেয়াদের শুরু থেকে `least(p_today, to_day)` পর্যন্ত কোনো দিন বাকি।
    - data-তে `days` (বাকি দিনের সংখ্যা) যোগ হবে।
    - per_draw-এর অংশ আর `draw_today` অপরিবর্তিত।

- [ ] **Step 1: Failing test।**
  - `exclude` নিয়মে একটা নামের মেয়াদের সব দিন দেওয়া, আরেকটার ১ দিন বাকি। তখন `_eligible_shares`-এ শুধু প্রথমটা থাকবে। `draw_preview` দ্বিতীয়টার `unpaid_days = 1` দেখাবে।
  - `warn` নিয়মে দুটোই eligible।
  - ১ম মেয়াদে জমা 12000 আর pot 10000 → ২য় ড্রয়ের `round_collected`-এ `carry = 2000`।
  - `set_round_pot` 9000 দিলে → pot 9000, আর notification `pot_changed`।
  - drawn ড্রয়ে `set_round_pot` → `ROUND_DRAWN`। সদস্য হিসেবে → `NOT_MANAGER`।
  - ১ম ড্রয়ের তারিখ ২ দিন এগিয়ে আনলে ১ম মেয়াদের শেষ ২ দিনের কিস্তির `round_id` ২য় ড্র হয়ে যাবে। পিছিয়ে দিলে উল্টোটা।
  - পরের ড্রয়ের তারিখের দিন বা তার পরে → `DATE_OUT_OF_ORDER`। ড্র হয়ে যাওয়া আগের ড্রয়ের মেয়াদের কিস্তি কখনো নড়বে না।
  - `_send_reminders(ড্রয়ের আগের দিন)`: ভবিষ্যতের দিন গোনা হবে না। শুধু আজ পর্যন্ত বাকি থাকা নাম reminder পাবে, আর `days` ঠিক থাকবে।
  - per_draw কমিটির `draw_preview`-এর `unpaid_days` 0 বা 1, আর তার `set_round_date` আগের মতো কাজ করবে।
- [ ] **Step 2:** `scripts/db-test.sh` চালান। FAIL হবে।
- [ ] **Step 3:** Implement করুন।
- [ ] **Step 4:** `scripts/db-test.sh` চালান। সব সবুজ হবে।
- [ ] **Step 5: Commit:** `feat(db): daily eligibility, collected and carry, pot change, date change, reminders`

### Task 4: লাইভে migration চালানো (controller করবেন)

- [ ] **Step 1:** মালিকের কাছে অনুমতি নিন: "লাইভ Supabase-এ `20261212000100_daily_kisti.sql` চালাব?" অনুমতি না পেলে এখানে থামুন।
- [ ] **Step 2:** `scripts/db-migrate.sh --status` চালান। শুধু এই ফাইলটা pending দেখাবে।
- [ ] **Step 3:** `scripts/db-migrate.sh` চালান। কোনো error আসবে না।
- [ ] **Step 4:** `scripts/db-test.sh` আবার চালান। সব সবুজ হবে। Idempotent migration হওয়ায় 14 নম্বর ফাইলের `\ir` ক্ষতি করে না।
- [ ] **Step 5:** কিছু commit করার নেই।

## App

### Task 5: Model, repository, error code

**Files:**
- Modify:
  - `apps/mobile/lib/features/committees/committee_models.dart` (`Committee`)
  - `apps/mobile/lib/features/committees/committee_repository.dart` (`createCommittee`, `startCommittee`)
  - `apps/mobile/lib/features/kisti/kisti_models.dart`, `kisti_repository.dart`, `kisti_providers.dart`
  - `apps/mobile/lib/features/draw/draw_models.dart`, `draw_repository.dart`, `draw_providers.dart`
  - `apps/mobile/lib/core/errors.dart`
  - `apps/mobile/lib/features/notifications/push_service.dart`
  - translations
- Test: `apps/mobile/test/daily_repository_test.dart`, `apps/mobile/test/push_service_test.dart`

**Interfaces:**
- Produces:
  - **কমিটির model:**
    - `enum KistiMode { perDraw, daily }`, wire মান `'per_draw' | 'daily'`, `parse` না চিনলে `perDraw`।
    - `Committee` পাবে `kistiMode` আর `drawAmount` (`int?`)।
  - **কমিটির repository:**
    - `CommitteeRepository.createCommittee({..., KistiMode kistiMode = KistiMode.perDraw, int? drawAmount})`। এটা `p_kisti_mode` আর `p_draw_amount` পাঠাবে।
    - `startCommittee(String id, {DateTime? firstDraw})`। এটা `p_first_draw` পাঠাবে, `yyyy-MM-dd` আকারে।
  - **কিস্তির model:**
    - `PaymentInfo` আর `PaymentLogEntry` পাবে `DateTime? forDate`।
    - `class DayKisti { String shareId; String label; String memberId; bool paid; PaymentInfo? payment; int paidDays; int totalDays; }`
  - **কিস্তির repository:**
    - `KistiRepository.dayKisti({required String roundId, required DateTime day, required DateTime from, required DateTime to, String? myMemberId}) → Future<List<DayKisti>>`। ড্রয়ের public payments একবার পড়ে দিন আর নাম ধরে হিসাব করবে। আমার নামগুলো আগে থাকবে, এখনকার `roundKisti`-এর মতো।
    - `shareDays({required String shareId, required DateTime from, required DateTime to}) → Future<Set<DateTime>>`: দেওয়া দিনগুলো।
    - `recordDays({shareId, from, to, paidOn, method, txn, note}) → Future<int>`
    - `recordDayBulk({committeeId, day, shareIds, paidOn, method}) → Future<int>`
  - **কিস্তির provider:**
    - `roundPeriodProvider` (family `({committeeId, roundId})`) → `({DateTime from, DateTime to})`। এটা `roundsProvider` আর `Committee.startedAt` থেকে app-এই হিসাব করবে, server-এর নিয়মেই।
    - `dayKistiProvider` (family `({committeeId, roundId, day})`)।
  - **ড্রয়ের model:**
    - `PoolEntry.unpaidDays` (`int`)।
    - `class RoundCollected { int collected; int carry; int pot; }`
  - **ড্রয়ের repository:**
    - `DrawRepository.collected(String roundId) → Future<RoundCollected>`
    - `setRoundPot(String roundId, int amount) → Future<void>`
  - **ড্রয়ের provider:** `roundCollectedProvider` (family, autoDispose)। Realtime event এলে এটাও invalidate হবে, যেমন অন্য provider হয়।
  - **Error আর push:**
    - `hintCodes`-এ চারটা নতুন code, আর translation-এ `errors.*` বার্তা।
    - `tabForPushKind('pot_changed') == 2`।

- [ ] **Step 1: Failing test।** Fake Remote দিয়ে করতে হবে, যেমন এখনকার repository test-এ।
  - `Committee.fromJson` `kisti_mode`/`draw_amount` পড়তে পারে। পুরনো row-এ এই ঘর না থাকলে `perDraw` ধরে।
  - `createCommittee` daily হলে params-এ `p_kisti_mode: 'daily'` আর `p_draw_amount: 10000` যায়।
  - `startCommittee(firstDraw: 2027-01-05)` দিলে `p_first_draw: '2027-01-05'` যায়।
  - `dayKisti`: ৩টা নাম, ১০ দিনের মেয়াদ, fake payments-এ নাম ১-এর ১০ দিনই দেওয়া আর নাম ২-এর ৩ দিন → `paidDays` 10 আর 3, `totalDays` 10, আর বাছা দিনের `paid` ঠিক।
  - `recordDays` পাঠায় `p_share, p_from, p_to, p_paid_on, p_method`।
  - `collected` সারিটা `RoundCollected`-এ পরিণত হয়।
  - `tabForPushKind('pot_changed') == 2`।
- [ ] **Step 2:** নতুন test ফাইল চালান। FAIL হবে।
- [ ] **Step 3:** Implement করুন।
- [ ] **Step 4:** `flutter test && flutter analyze` চালান। PASS হবে।
- [ ] **Step 5: Commit:** `feat(mobile): daily kisti data layer`

### Task 6: কমিটি খোলা আর শুরুর নিশ্চিত-পাতা

**Files:**
- Modify: `apps/mobile/lib/features/committees/create_committee_screen.dart`, যে পাতায় "কমিটি শুরু করুন" নিশ্চিত হয় (`committee_settings_screen.dart` বা `summary_tab.dart`, যেখানে এখন `startCommittee` ডাকা হয়), translations
- Test: `apps/mobile/test/create_committee_daily_test.dart`

**Interfaces:**
- Consumes: Task 5-এর `createCommittee`, `startCommittee`, `KistiMode`।

**কী থাকবে:**
- **কমিটি খোলা:**
  - "কিস্তি কীভাবে দেবে" অংশে দুটো `OptionCard`: "প্রতি ড্রয়ে একবার" (default) আর "প্রতিদিন"।
  - প্রতিদিন বাছলে:
    - টাকার ঘরের লেবেল হবে "প্রতিদিনের কিস্তি (প্রতি নাম)"।
    - একটা নতুন ঘর আসবে "প্রতি ড্রয়ে বিজয়ী পাবে" (`AppField`, শুধু সংখ্যা, > 0)।
    - নিচে আন্দাজ দেখাবে: "প্রতি নাম দিনে {daily} ৳ · ১০ নাম হলে দিনে {daily×10} ৳ · লক্ষ্যে ≈ {ceil(drawAmount / (daily×10))} দিন"। ১০ নাম শুধু উদাহরণ, সংখ্যাটা লেখায় বলা থাকবে।
- **শুরুর নিশ্চিত-পাতা:**
  - ১ম ড্রয়ের তারিখ দেখাবে, সাথে "বদলান" (`showCalendarSheet`, আজকের আগের দিন বাছা যাবে না)।
  - তারিখ আজকের আগে হলে "শুরু করুন" বোতাম বন্ধ থাকবে। সাথে লেখা: "১ম ড্রয়ের তারিখ পার হয়ে গেছে, নতুন তারিখ দিন"।
  - বদলানো তারিখ `startCommittee(firstDraw:)`-এ যাবে।
  - এটা দুই ধরনের কমিটিতেই।

- [ ] **Step 1: Failing test।**
  - `daily option shows draw amount field and estimate`
  - `daily create sends kisti mode and draw amount`
  - `per draw create is unchanged`
  - `start with a past first draw date requires a new date`
  - `start sends the changed first draw date`
- [ ] **Step 2:** FAIL হবে।
- [ ] **Step 3:** Implement করুন।
- [ ] **Step 4:** `flutter test && flutter analyze` চালান। PASS হবে।
- [ ] **Step 5: Commit:** `feat(mobile): create a daily kisti committee; pick a new first draw date on start`

### Task 7: কিস্তি ট্যাবের দৈনিক রূপ

**Files:**
- Create:
  - `apps/mobile/lib/features/kisti/daily_kisti_view.dart`: দিনের তালিকা।
  - `apps/mobile/lib/features/kisti/share_days_sheet.dart`: নামের ক্যালেন্ডার আর range জমা।
- Modify:
  - `apps/mobile/lib/features/kisti/kisti_tab.dart`: `committee.kistiMode == daily` হলে ড্র বাছাইয়ের নিচে `DailyKistiView` দেখাবে।
  - `apps/mobile/lib/features/kisti/payment_log_sheet.dart`: `forDate` থাকলে সারিতে "{date}-র কিস্তি"।
  - translations (`kisti.daily.*`)
- Test: `apps/mobile/test/daily_kisti_test.dart`

**Interfaces:**
- Consumes: Task 5-এর `dayKistiProvider`, `roundPeriodProvider`, `KistiRepository.recordDays` / `recordDayBulk` / `updatePayment` / `deletePayment`, আর এখনকার `showPaymentSheet` / `showPaymentDetailSheet`।
- Produces: `DailyKistiView({required Committee committee, required RoundLite round, required bool isManager})`, `showShareDaysSheet(BuildContext, WidgetRef, {required Committee committee, required RoundLite round, required String shareId, required String label, required bool canWrite})`।

**কী থাকবে:** spec-এর "কিস্তি ট্যাব (দৈনিক কমিটি)" অংশের নকশা অনুযায়ী।
- **দিন বাছাই:**
  - `‹  আজ  ›` দিয়ে দিন বদলানো যাবে।
  - শুরুতে থাকবে আজ, যদি আজ মেয়াদের মধ্যে পড়ে। নইলে মেয়াদের শেষ দিন।
  - মেয়াদের বাইরে যাওয়া যাবে না।
- **উপরের সারাংশ:** "এই দিনে দিয়েছে {n}/{total}" আর "এই ড্রয়ে মোট {sumPaidDays}/{days×names} দিন"।
- **প্রতিটা নামের সারি:** "{paidDays}/{totalDays} দিন"। টিক দেওয়া, bulk, আর জমা, বদল ও মোছার আচরণ এখনকার per_draw তালিকার মতো, শুধু ওই দিনের জন্য।
- **নামে চাপলে:** `share_days_sheet` খুলবে।
  - মেয়াদের মাস-ক্যালেন্ডার: দেওয়া দিন সবুজ (`palette.success`), বাকি দিন লাল (`palette.danger`), ভবিষ্যতের দিন ধূসর।
  - ম্যানেজার দুইবার চেপে range বাছবেন। তারপর "এই {k} দিনের কিস্তি জমা করুন" চাপলে `showPaymentSheet`-এর মতো তারিখ আর মাধ্যম বাছবেন, তারপর `recordDays`।
  - Toast-এ দেখাবে কয়টা লেখা হলো। আগে দেওয়া থাকলে লেখা হবে "{n}টা নতুন, {m}টা আগেই দেওয়া ছিল"।
- **ড্র হয়ে যাওয়া মেয়াদ:** বদল আর মোছা বন্ধ, নতুন লেখা চালু। এটা এখনকার নিয়মের মতোই।

- [ ] **Step 1: Failing test।**
  - `daily tab shows day picker defaulting to Dhaka today`
  - `cannot step before period start or after its end`
  - `row shows paid days out of period days`
  - `bulk ticks for the chosen day call recordDayBulk with that day`
  - `share sheet range records the selected days and toasts skipped ones`
  - `member sees calendar read-only`
  - `per draw committee still shows the old list`
- [ ] **Step 2:** FAIL হবে।
- [ ] **Step 3:** Implement করুন।
- [ ] **Step 4:** `flutter test && flutter analyze` চালান। PASS হবে।
- [ ] **Step 5: Commit:** `feat(mobile): daily kisti tab — day list and per-name calendar`

### Task 8: ড্র ট্যাব, সারাংশ আর Home-এ দৈনিক কমিটি

**Files:**
- Modify:
  - `apps/mobile/lib/features/draw/draw_tab.dart`, `draw_tab_parts.dart`, `round_actions.dart`
  - `apps/mobile/lib/features/committees/summary_tab.dart`
  - translations (`draw.daily.*`)
- Test: `apps/mobile/test/daily_draw_test.dart`

**Interfaces:**
- Consumes: Task 5-এর `roundCollectedProvider`, `DrawRepository.setRoundPot`, `PoolEntry.unpaidDays`।
- Produces: `Future<bool> changeRoundPot(BuildContext, WidgetRef, {required Committee committee, required RoundLite round})` (`round_actions.dart`-এ)।

**কী থাকবে:**
- **চলতি ড্রয়ের কার্ড (শুধু daily):**
  - অগ্রগতির বার: "জমা {collected} / {pot} ৳"। `carry > 0` হলে ছোট লেখায় "আগের থেকে {carry} ৳ সহ"।
  - বারের প্রস্থ `min(1, collected/pot)`, motion token দিয়ে animate হবে।
- **ঘোরানোর আগে সতর্কতা (শুধু daily):**
  - `collected < pot` হলে "চাকা ঘোরান"-এ চাপলে আগে `AppDialog` আসবে: "লক্ষ্যের {pot − collected} ৳ এখনো জমা হয়নি। তবুও ড্র করবেন?"
  - নিশ্চিত করলে তবেই `drawRound` ডাকা হবে।
- **বাকি থাকা নামের লাইন (শুধু daily):** "চাকায় নেই" আর লাল চিহ্নের লাইনে নামের পাশে "({n} দিন বাকি)"।
- **টাকা বদলান:**
  - upcoming ড্রয়ের সারিতে ম্যানেজার "তারিখ বদলান"-এর পাশে "টাকা বদলান" পাবেন, শুধু daily কমিটিতে।
  - চাপলে `AppDialog` আসবে, ভেতরে সংখ্যার field, শুরুতে এখনকার pot বসানো। তারপর `setRoundPot`, শেষে toast।
- **তারিখ বদল (daily):** নিশ্চিত করার লেখার শেষে যোগ হবে: "আগে লেখা কিস্তি নতুন তারিখ অনুযায়ী ঠিক ড্রয়ে চলে যাবে।" Server-এর `DATE_OUT_OF_ORDER` `friendlyError`-এ দেখাবে।
- **সারাংশ ট্যাব:**
  - daily হলে "প্রতি কিস্তি"-র জায়গায় দেখাবে "প্রতিদিনের কিস্তি"।
  - "প্রতি ড্রয়ে পাবে"-তে দেখাবে পরের upcoming ড্রয়ের pot।
  - Home-এর `CommitteeCard.nextPot` এমনিতেই `rounds.pot` থেকে আসে। তাই সেটা যাচাই করে দেখতে হবে, বদলানোর দরকার নেই।

- [ ] **Step 1: Failing test।**
  - `daily current card shows collected over pot with carry`
  - `spin below target asks first; cancel sends nothing; confirm draws once`
  - `spin at or above target draws without asking`
  - `excluded line shows unpaid day counts`
  - `manager changes a round pot; member and blocked see no button`
  - `per draw draw tab unchanged (no progress bar, no pot button)`
  - `summary shows daily labels and next round pot`
- [ ] **Step 2:** FAIL হবে।
- [ ] **Step 3:** Implement করুন।
- [ ] **Step 4:** `flutter test && flutter analyze` চালান। PASS হবে।
- [ ] **Step 5: Commit:** `feat(mobile): daily committee draw progress, below-target warning, pot change`

### Task 9: ফোনে পুরো পরীক্ষা, README আর APK

**Files:**
- Modify: `apps/mobile/README.md` ("কোন ধাপে কী" অংশে দৈনিক কিস্তি যোগ হবে)

- [ ] **Step 1:** `flutter test && flutter analyze` চালান। সব PASS হবে।
- [ ] **Step 2: হাতে পুরো flow, emulator-এ** (controller করবেন; লাইভে TU1 ম্যানেজার, TU2 আর Rahim সদস্য)।
  1. **নতুন daily কমিটি তৈরি:** "Daily Test", দিনে 100 ৳, প্রতি ড্রয়ে 900 ৳, প্রতি 3 দিনে ড্র, `exclude` নিয়ম।
     - TU2 আর Rahim join করবেন, তারপর কমিটি শুরু। মোট ৩টা নাম।
     - শুরুর পাতায় ১ম ড্রয়ের তারিখ বদলে দেখুন।
  2. **কিস্তি ট্যাব:**
     - আজকের দিনে দুটো নামের কিস্তি একসাথে জমা করুন।
     - TU2-এর ক্যালেন্ডারে ৩ দিনের range জমা করুন।
     - TU2-এর ফোনে একটাই push আসবে।
  3. **ড্র ট্যাব:**
     - জমার বার ঠিক দেখাচ্ছে কিনা দেখুন।
     - ১ম ড্রয়ের তারিখ আজ করুন। লক্ষ্যের কম জমা থাকলে সতর্কতা আসবে।
     - বাকি থাকা নাম চাকার বাইরে থাকবে, পাশে লেখা থাকবে কয় দিন বাকি।
     - ড্র করুন।
  4. **টাকা বদল:** ২য় ড্রয়ের টাকা বদলান। সদস্যরা push পাবেন।
  5. **সারাংশ আর Home:** সারাংশে দৈনিক লেবেল আর পরের ড্রয়ের টাকা ঠিক আছে। Home কার্ডও ঠিক আছে।
  6. **এখনকার "Test Committee":** খুলে দেখুন কিছু বদলায়নি।
  7. **থিম:** Light আর dark দুই theme-এ স্ক্রিনশট নিন।
- [ ] **Step 3:** `flutter build apk --release --dart-define-from-file=env/dev.json` চালান।
- [ ] **Step 4: Commit:** `docs(mobile): daily kisti in the README`
