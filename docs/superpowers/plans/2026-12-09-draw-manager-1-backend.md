# ড্র ম্যানেজার — Plan ১/৩: Backend (Supabase) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** ড্র ম্যানেজারের পুরো database, নিয়ম (RPC), নিরাপত্তা (RLS), notification আর Edge Function বানানো, যাতে mobile app (Plan ২) আর admin panel (Plan ৩) শুধু এগুলো ডাকলেই চলে।

**Architecture:** নতুন Supabase project (Postgres 17, Mumbai)। মেস ম্যানেজারের ধাঁচ: `supabase/migrations/*.sql` তারিখ ধরে, প্রতিটা file এক transaction; নিয়মওয়ালা সব লেখা `security definer` RPC দিয়ে, error-এ `hint` code; পড়া সরাসরি `select`, RLS দিয়ে সীমিত। Test হলো `supabase/tests/*.sql`, প্রতিটা নিজে `begin … rollback`, মেস ম্যানেজারের `smoke.sql`-এর helper (`as_user`, `ok`, `fails`) দিয়ে।

**Tech Stack:** Supabase (Postgres 17, Auth, Realtime, pg_cron, pg_net, Edge Functions/Deno), `psql`, bash।

**Spec:** [docs/superpowers/specs/2026-12-09-draw-manager-design.md](../specs/2026-12-09-draw-manager-design.md)
**রেফারেন্স কোড (শুধু পড়া/কপি):** `/Users/imam/mess manager/` — বিশেষ করে `scripts/db-migrate.sh`, `scripts/db-test.sh`, `supabase/tests/smoke.sql` (helper), `supabase/migrations/*_core.sql` (`set_updated_at`, `_require_auth`), `supabase/functions/send-push/`, `*_admin*.sql`।

**তিনটা plan:** ১ = backend (এটা), ২ = Flutter app, ৩ = Next.js admin panel। ২ আর ৩ এই plan-এর RPC নাম আর table-এর উপর দাঁড়াবে।

## Global Constraints

- সব নিয়ম database-এ (RLS/RPC); app-এ লুকানো যথেষ্ট না।
- প্রতিটা নতুন table: `enable row level security`, policy, আর `grant select, insert, update, delete on public.<t> to authenticated, service_role;` (নতুন project নিজে grant দেয় না)।
- প্রতিটা RPC: `language plpgsql security definer set search_path = ''`, শুরুতে `public._require_auth()`; ভুলে `raise exception '<english>' using hint = '<CODE>'`।
- টাকা পূর্ণ সংখ্যা টাকায় (`integer`), পয়সা নেই।
- ফোন নম্বর সবসময় `+8801XXXXXXXXX` আকারে রাখা (বাংলা অঙ্কও গ্রহণযোগ্য)।
- Auth: SMS/OTP নেই। Supabase email auth, **Confirm email বন্ধ**; app ফোন থেকে আভ্যন্তরীণ email বানায়: `8801XXXXXXXXX@phone.drawmanager.app` (শুধু অঙ্ক, `+` ছাড়া)। User কখনো এটা দেখে না।
- Random: `extensions.gen_random_bytes` (pgcrypto); `random()` কখনো না।
- Bangladesh সময়: তারিখের তুলনা `(now() at time zone 'Asia/Dhaka')::date` দিয়ে।
- Hint code (app এগুলো অনুবাদ করবে): `NOT_AUTH, INVALID_PHONE, PHONE_TAKEN, INVALID_CODE, ALREADY_MEMBER, NOT_MANAGER, NOT_MEMBER, COMMITTEE_BLOCKED, COMMITTEE_NOT_SETUP, COMMITTEE_NOT_RUNNING, NOT_ENOUGH_SHARES, INVALID_AMOUNT, INVALID_CADENCE, ALREADY_PAID, ROUND_DRAWN, ROUND_NOT_NEXT, TOO_EARLY, NO_ELIGIBLE, ALREADY_CANCELLED, NOT_LATEST_DRAW, CANCEL_WINDOW_PASSED, REASON_REQUIRED, RESET_NOT_ALLOWED`।

## Review Focus

1. **দুইজন একসাথে "চাকা ঘোরান" চাপলে** (দুই device, একই ম্যানেজার) একটাই ফল হবে, দ্বিতীয়টা `ROUND_DRAWN` পাবে — Task 6-এ lock test।
2. **একই নম্বর ভিন্ন লেখায়** (`01712…`, `+8801712…`, `৮৮০১৭১২…`) দুটো account খোলা যাবে না — Task 2-এ test।
3. **ড্রয়ের ঠিক আগে ম্যানেজার কারো কিস্তি মুছে দিলে** সেটা `payment_log`-এ সবাই দেখবে আর বাদ পড়া নামের মালিক notification পাবে — Task 5 আর Task 8-এ test।
4. **"প্রতি মাসের ৩১ তারিখ"** ফেব্রুয়ারিতে ২৮/২৯ হবে, আর পরের মাসে আবার ৩১-এ ফিরবে (ছোট মাসে আটকে যাবে না) — Task 4-এ test।
5. **এক কমিটির সদস্য অন্য কমিটির কিছুই দেখবে না**, এমনকি `pending` অবস্থায় নিজের কমিটির হিসাবও না — Task 9-এ test।

---

## File Structure

```
draw-manager/
  .gitignore  .env.example  README.md
  scripts/db-migrate.sh  scripts/db-test.sh        (মেস ম্যানেজার থেকে কপি; test-এ `_` দিয়ে শুরু file বাদ)
  supabase/
    README.md                                       RPC তালিকা, hint, dashboard setup
    migrations/
      20261209000100_core.sql          extensions, helpers, profiles, normalize_phone, device_tokens
      20261209000200_committees.sql    committees, committee_members, shares, join code, membership RPC
      20261209000300_rounds.sql        rounds, _draw_dates, start_committee, set_round_date
      20261209000400_payments.sql      payments, payment_log, payment RPC
      20261209000500_draw.sql          draw_round, cancel_draw, cancelled_draws, mark_payout
      20261209000600_admin_ops.sql     transfer_share, admin_set_manager, set_committee_blocked, reset checks
      20261209000700_notifications.sql notifications, triggers, reminders (cron), push hook
      20261209000800_activity.sql      activity_log + triggers
      20261209000900_rls_grants.sql    সব policy + grant + realtime publication
      20261209001000_admin_panel.sql   মেস ম্যানেজারের admin tables (ছাঁটা)
    tests/
      _helpers.sql  01_profiles.sql  02_committees.sql  03_rounds.sql  04_payments.sql
      05_draw.sql  06_admin_ops.sql  07_notifications.sql  08_rls.sql
    functions/
      send-push/index.ts              মেস ম্যানেজার থেকে, kind ও বাংলা লেখা বদলে
      manager-reset-password/index.ts
      email-code/index.ts             email যাচাই আর password reset code
```

---

### Task 1: Repo, script আর test harness

**Files:**
- Create: `.gitignore`, `.env.example`, `scripts/db-migrate.sh`, `scripts/db-test.sh`, `supabase/tests/_helpers.sql`, `supabase/tests/00_harness.sql`, `README.md`

**Interfaces:**
- Produces: প্রতিটা test file শুরু হয় `\ir _helpers.sql` দিয়ে (যেটা `begin;` করে আর `pg_temp.as_user(uuid)`, `pg_temp.as_admin_db()`, `pg_temp.ok(bool,text)`, `pg_temp.fails(sql,expect,label)`, `pg_temp.new_user(id uuid, name text, phone text) returns uuid` বানায়), আর শেষ হয় `rollback;` দিয়ে।

- [ ] **Step 1:** `git init`, `main` থেকে branch `backend`। `.gitignore`-এ `.env`, `*.json` service-account, `node_modules`, `build/`।
- [ ] **Step 2:** `scripts/db-migrate.sh` মেস ম্যানেজার থেকে হুবহু কপি। `scripts/db-test.sh` কপি, loop বদলে `for f in "$ROOT"/supabase/tests/[0-9]*.sql`। `.env.example` মেস ম্যানেজারের মতো (একই key নাম)।
- [ ] **Step 3:** `_helpers.sql`: smoke.sql-এর helper চারটা হুবহু, সাথে `new_user` যেটা `auth.users`-এ row দেয় `email = digits(phone)||'@phone.drawmanager.app'`, `raw_user_meta_data = {"full_name":name,"phone":phone}`।
- [ ] **Step 4: Harness test লেখো** — `00_harness.sql`: `select pg_temp.ok(1 = 1, 'harness');` তারপর `rollback;`
- [ ] **Step 5:** নতুন Supabase project বানিয়ে `.env` ভরো (মালিক করবেন; না থাকলে থামো আর বলো)। Run: `scripts/db-test.sh` → Expected: `== 00_harness.sql` আর `ok  harness`।
- [ ] **Step 6: Commit** `chore: scaffold repo, db scripts and test harness`

### Task 2: Core — profiles আর ফোন নম্বর

**Files:**
- Create: `supabase/migrations/20261209000100_core.sql`, `supabase/tests/01_profiles.sql`

**Interfaces:**
- Produces: `public.normalize_phone(p text) returns text`; `public._require_auth() returns uuid`; `public.set_updated_at()` trigger fn; table `profiles(id uuid pk → auth.users, full_name text not null, phone text unique not null, email text, email_verified boolean default false, avatar_url text, is_blocked boolean default false, must_change_password boolean default false, locale text default 'bn', created_at, updated_at)`; table `device_tokens` (মেস ম্যানেজারের মতো); RPC `update_my_profile(p_full_name text, p_avatar_url text) returns void`।

- [ ] **Step 1: Failing test লেখো** — `01_profiles.sql`:
```sql
\ir _helpers.sql
select pg_temp.ok(public.normalize_phone('01712345678') = '+8801712345678', 'local');
select pg_temp.ok(public.normalize_phone('+880 1712-345678') = '+8801712345678', 'spaces/dash');
select pg_temp.ok(public.normalize_phone('৮৮০১৭১২৩৪৫৬৭৮') = '+8801712345678', 'bangla digits');
select pg_temp.fails($$select public.normalize_phone('0171234')$$, 'INVALID_PHONE', 'too short');
select pg_temp.fails($$select public.normalize_phone('01212345678')$$, 'INVALID_PHONE', 'bad operator digit');
select pg_temp.new_user('00000000-0000-0000-0000-00000000000a', 'করিম', '01712345678');
select pg_temp.ok((select phone from public.profiles where id = '00000000-0000-0000-0000-00000000000a') = '+8801712345678', 'profile auto-created with normalized phone');
select pg_temp.fails($$select pg_temp.new_user('00000000-0000-0000-0000-00000000000b', 'নকল', '+880 1712 345678')$$, 'PHONE_TAKEN', 'same number other format');
rollback;
```
- [ ] **Step 2:** Run `scripts/db-test.sh` → Expected: FAIL (`function public.normalize_phone does not exist`)।
- [ ] **Step 3: Implement** — `normalize_phone`: বাংলা অঙ্ক `translate(p, '০১২৩৪৫৬৭৮৯', '0123456789')`, অঙ্ক ছাড়া সব বাদ, সামনের `88` থাকলে বাদ, ফল অবশ্যই `^01[3-9][0-9]{8}$` মিলবে, নইলে `INVALID_PHONE`; ফেরত `'+88' || digits`। `handle_new_user` trigger (`after insert on auth.users`): metadata থেকে নাম আর `normalize_phone(meta->>'phone')`; unique ভাঙলে `PHONE_TAKEN` hint দিয়ে raise (signup ব্যর্থ হবে)। `update_my_profile` শুধু নিজের নাম/ছবি বদলায় (নাম trim, খালি হলে `INVALID_NAME`)। ফোন আর email বদলানো Edge Function দিয়ে (Task 10)।
- [ ] **Step 4:** `scripts/db-migrate.sh && scripts/db-test.sh` → Expected: `01_profiles.sql`-এর সব `ok`।
- [ ] **Step 5: Commit** `feat(db): profiles with normalized unique phone`

### Task 3: কমিটি, সদস্য, নাম আর join

**Files:**
- Create: `supabase/migrations/20261209000200_committees.sql`, `supabase/tests/02_committees.sql`

**Interfaces:**
- Consumes: Task 2-এর `profiles`, `normalize_phone`, `_require_auth`।
- Produces:
  - enum `committee_status ('setup','running','finished')`, `member_status ('pending','approved','rejected','removed')`, `member_role ('manager','member')`, `cadence_kind ('every_n_days','monthly_day')`, `unpaid_rule ('exclude','warn')`।
  - table `committees(id, name, installment int check >0, cadence cadence_kind, cadence_value int, first_draw_date date, unpaid_rule unpaid_rule default 'exclude', join_code text unique, status committee_status default 'setup', is_blocked bool default false, manager_id uuid → profiles, archived_by_manager bool default false, created_at, started_at)`।
  - table `committee_members(id, committee_id, user_id uuid null, display_name text, phone text null, role member_role, status member_status, requested_at, approved_at)`; unique `(committee_id, user_id)` যেখানে user_id not null।
  - table `shares(id, committee_id, member_id → committee_members, label text, created_at)`।
  - helpers: `is_committee_member(c uuid) returns bool` (caller approved), `is_committee_manager(c uuid) returns bool`, `_assert_manager(c uuid)` (raise `NOT_MANAGER`/`COMMITTEE_BLOCKED`)।
  - RPC: `create_committee(p_name text, p_installment int, p_cadence cadence_kind, p_cadence_value int, p_first_draw date, p_unpaid_rule unpaid_rule) returns uuid`; `request_join(p_code text) returns uuid`; `pending_join_requests(p_committee uuid) returns table(member_id uuid, user_id uuid, display_name text, phone text, requested_at timestamptz, offline_match_id uuid, offline_match_name text)`; `respond_join_request(p_member uuid, p_approve bool, p_shares int default 1, p_link_offline uuid default null) returns void`; `add_offline_member(p_committee uuid, p_name text, p_phone text default null, p_shares int default 1) returns uuid`; `add_shares(p_member uuid, p_count int) returns int`; `rename_share(p_share uuid, p_label text) returns void`; `remove_share(p_share uuid) returns void`; `regenerate_join_code(p_committee uuid) returns text`; `update_committee(p_committee uuid, p_name text, p_unpaid_rule unpaid_rule) returns void`; `delete_committee(p_committee uuid) returns void` (শুধু `setup`, নইলে `COMMITTEE_NOT_SETUP`); `set_archived(p_committee uuid, p_archived bool) returns void` (ম্যানেজারের নিজের তালিকা থেকে লুকানো)।

- [ ] **Step 1: Failing test লেখো** — `02_committees.sql` (user: a=ম্যানেজার করিম, b=রহিম, c=সালমা, d=বাইরের); assert করো:
  - `create_committee('মাসিক ৫০০০', 5000, 'monthly_day', 10, '2027-01-10', 'exclude')` → a manager, `join_code ~ '^DRW-[A-Z0-9]{4}$'`, status `setup`।
  - `create_committee(..., 0, ...)` → `INVALID_AMOUNT`; `monthly_day` আর value 32 → `INVALID_CADENCE`; `every_n_days` আর 0 → `INVALID_CADENCE`।
  - b `request_join(lower(code))` → `pending`; আবার → `ALREADY_MEMBER`; `request_join('DRW-XXXX')` → `INVALID_CODE`।
  - b (pending) `is_committee_member` = false।
  - c `respond_join_request(...)` → `NOT_MANAGER`।
  - a `add_offline_member(c, 'রহিম', '01812990011', 1)` তারপর b-এর ফোন `01812990011` হলে `pending_join_requests` সারিতে `offline_match_name = 'রহিম'`; `respond_join_request(b_req, true, 0, offline_id)` → offline সারি এখন `user_id = b`, status approved, তার shares অক্ষত, আর b-এর pending সারি মুছে যায়।
  - a `add_shares(a_member, 2)` → label `'করিম-১'`, `'করিম-২'` (বাংলা অঙ্ক)।
  - `regenerate_join_code` পরে পুরনো code → `INVALID_CODE`।
- [ ] **Step 2:** Run → FAIL।
- [ ] **Step 3: Implement** — join code: `'DRW-'` + ৪ অক্ষর `ABCDEFGHJKLMNPQRSTUVWXYZ23456789` থেকে (`gen_random_bytes`), unique না হওয়া পর্যন্ত loop। `create_committee` creator-কে `role manager, status approved, display_name = profile নাম` দিয়ে সদস্য বানায় (নাম শুরুতে ০টা)। `request_join` blocked কমিটিতে `COMMITTEE_BLOCKED`। `respond_join_request` running কমিটিতে `p_shares > 0` হলে `COMMITTEE_RUNNING` (শুধু link বা ০ নাম)। Share label: `display_name` + (সদস্যের ১টার বেশি নাম হলে) `-` + বাংলা ক্রমিক। `remove_share` শুধু `setup`-এ, নইলে `COMMITTEE_NOT_SETUP`।
- [ ] **Step 4:** migrate + test → সব `ok`।
- [ ] **Step 5: Commit** `feat(db): committees, members, shares and join flow`

### Task 4: ড্রয়ের তালিকা আর কমিটি শুরু

**Files:**
- Create: `supabase/migrations/20261209000300_rounds.sql`, `supabase/tests/03_rounds.sql`

**Interfaces:**
- Consumes: Task 3-এর table আর `_assert_manager`।
- Produces: enum `round_status ('upcoming','drawn')`; table `rounds(id, committee_id, number int, scheduled_date date, status round_status default 'upcoming', winner_share_id uuid null, winner_member_id uuid null, pot int, drawn_at, drawn_by, eligible_share_ids uuid[], cancel_count int default 0, payout_given_at date, payout_method text)`, unique `(committee_id, number)`; `public._draw_dates(p_cadence cadence_kind, p_value int, p_first date, p_n int) returns date[]`; RPC `start_committee(p_committee uuid) returns int`; `set_round_date(p_round uuid, p_date date) returns void`।

- [ ] **Step 1: Failing test লেখো** — `03_rounds.sql`:
```sql
\ir _helpers.sql
select pg_temp.ok(public._draw_dates('monthly_day', 31, '2027-01-31', 4) = array['2027-01-31','2027-02-28','2027-03-31','2027-04-30']::date[], 'month-end clamps and returns');
select pg_temp.ok(public._draw_dates('monthly_day', 10, '2027-01-10', 2) = array['2027-01-10','2027-02-10']::date[], 'monthly 10th');
select pg_temp.ok(public._draw_dates('every_n_days', 15, '2027-01-01', 3) = array['2027-01-01','2027-01-16','2027-01-31']::date[], 'every 15 days');
-- start: কমিটি with 1 share → NOT_ENOUGH_SHARES; with 3 shares → 3 rounds, pot = 3*5000, status running, started_at set
-- start again → COMMITTEE_NOT_SETUP; add_shares after start → COMMITTEE_RUNNING
-- set_round_date on upcoming round 2 → changed, round 3 unchanged
rollback;
```
  (মন্তব্য করা সারিগুলো Task 3-এর মতো `ok`/`fails` দিয়ে লেখো।)
- [ ] **Step 2:** Run → FAIL।
- [ ] **Step 3: Implement** — `_draw_dates` `immutable`; monthly: মাস `k` = `first` মাস + k, দিন = `least(p_value, সেই মাসের শেষ দিন)`। `start_committee`: ম্যানেজার, `setup`, অন্তত ২টা share; `pot = installment × share সংখ্যা`; প্রতিটা তারিখে একটা round; `status running`। `set_round_date`: round `upcoming` না হলে `ROUND_DRAWN`।
- [ ] **Step 4:** migrate + test → সব `ok`।
- [ ] **Step 5: Commit** `feat(db): draw schedule and start committee`

### Task 5: কিস্তি আর কিস্তির বদলের ইতিহাস

**Files:**
- Create: `supabase/migrations/20261209000400_payments.sql`, `supabase/tests/04_payments.sql`

**Interfaces:**
- Consumes: `rounds`, `shares`, `_assert_manager`।
- Produces: table `payments(id, committee_id, round_id, share_id, amount int, paid_on date, method text check in ('cash','bkash','nagad','rocket','bank','other'), txn_id text, note text, recorded_by uuid, created_at, updated_at)`, unique `(round_id, share_id)`; table `payment_log(id, committee_id, round_id, share_id, actor_id, action text check in ('insert','update','delete'), amount int, paid_on date, old_paid_on date, method text, at timestamptz)` — **txn_id আর note নেই**; RPC `record_payment(p_round uuid, p_share uuid, p_paid_on date, p_method text, p_txn text default null, p_note text default null) returns uuid`; `record_payments_bulk(p_round uuid, p_shares uuid[], p_paid_on date, p_method text) returns int`; `update_payment(p_payment uuid, p_paid_on date, p_method text, p_txn text, p_note text) returns void`; `delete_payment(p_payment uuid) returns void`; view/fn `round_payment_status(p_round uuid) returns table(share_id uuid, label text, member_id uuid, paid boolean)`।

- [ ] **Step 1: Failing test লেখো** — assert:
  - `record_payment` → amount = committee installment (৫০০০), আর `payment_log`-এ একটা `insert` সারি।
  - একই (round, share) আবার → `ALREADY_PAID`।
  - `record_payments_bulk(r, [s1,s2,s3])` যেখানে s1 আগে দেওয়া → ফেরত `2`, কোনো error নেই।
  - অন্য কমিটির share দিয়ে → `NOT_MEMBER`।
  - আগাম: round ২-এর কিস্তি round ১ চলার সময় লেখা যায়।
  - `delete_payment` → `payment_log`-এ `delete` সারি, যেটা অন্য approved সদস্য `select` করতে পারে কিন্তু `txn_id` column-ই নেই।
  - round `drawn` হলে (`update rounds set status='drawn'` as admin_db) সেই round-এর `delete_payment`/`update_payment` → `ROUND_DRAWN`, কিন্তু নতুন `record_payment` চলে।
- [ ] **Step 2:** Run → FAIL।
- [ ] **Step 3: Implement** — `payment_log` লেখা `after insert/update/delete on payments` trigger দিয়ে, `actor_id = auth.uid()`। সব RPC কমিটি `running` বা `finished` চায় (`setup` → `COMMITTEE_NOT_RUNNING`), blocked → `COMMITTEE_BLOCKED`।
- [ ] **Step 4:** migrate + test → সব `ok`।
- [ ] **Step 5: Commit** `feat(db): installments with public change log`

### Task 6: ড্র, বাতিল আর টাকা হাতে দেওয়া

**Files:**
- Create: `supabase/migrations/20261209000500_draw.sql`, `supabase/tests/05_draw.sql`

**Interfaces:**
- Consumes: `rounds`, `payments`, `shares`, `committees.unpaid_rule`।
- Produces: table `cancelled_draws(id, round_id, winner_share_id, winner_member_id, drawn_at, cancelled_at, cancelled_by, reason text, eligible_share_ids uuid[])`; `public._eligible_shares(p_round uuid) returns uuid[]`; RPC `draw_round(p_round uuid) returns uuid` (winner share id); `cancel_draw(p_round uuid, p_reason text) returns void`; `mark_payout(p_round uuid, p_method text, p_on date) returns void`; fn `draw_preview(p_round uuid) returns table(share_id uuid, label text, eligible boolean, unpaid boolean)` (চাকা আর সতর্কতা দেখানোর জন্য, সদস্যরাও ডাকতে পারে)।

- [ ] **Step 1: Failing test লেখো** — কমিটি ৪টা share (s1..s4), `exclude` নিয়ম, round ১ তারিখ আজ:
  - আগের round বাকি থাকতে round ২ → `ROUND_NOT_NEXT`; ভবিষ্যৎ তারিখের round → `TOO_EARLY`।
  - কেউ কিস্তি দেয়নি → `NO_ELIGIBLE`।
  - s1,s2 দিয়েছে → winner ∈ {s1,s2}; `eligible_share_ids = {s1,s2}`; `winner_member_id` সেট; round `drawn`।
  - আবার `draw_round` → `ROUND_DRAWN`।
  - নিয়ম `warn` করে নতুন কমিটিতে কেউ না দিলেও ড্র হয়, eligible = সব না-জেতা share।
  - আগে জেতা share পরের round-এর eligible-এ থাকে না।
  - `cancel_draw(r1, '')` → `REASON_REQUIRED`; `cancel_draw(r1, 'ভুল')` → round `upcoming`, `cancel_count = 1`, `cancelled_draws`-এ সারি; আবার draw → চলে; আবার cancel → `ALREADY_CANCELLED`।
  - round ২ draw হওয়ার পর round ১ cancel → `NOT_LATEST_DRAW`; `drawn_at` ২৫ ঘণ্টা পিছিয়ে দিয়ে cancel → `CANCEL_WINDOW_PASSED`।
  - শেষ round draw → কমিটি `finished`; সেটা cancel → কমিটি আবার `running`।
  - সদস্য (manager না) `draw_round` → `NOT_MANAGER`।
  - **Concurrency (Review Focus ১):** একই transaction-এ দুইবার ডাকা যথেষ্ট না — `draw_round` round row `for update` lock নেয়, আর test-এ `pg_temp.ok(position('for update' in pg_get_functiondef('public.draw_round'::regproc)) > 0, 'draw locks the round')`।
- [ ] **Step 2:** Run → FAIL।
- [ ] **Step 3: Implement** — `draw_round`: round row `select … for update`; শর্ত চেক উপরের ক্রমে; eligible = এই কমিটির share, কোনো `drawn` round-এর winner না, আর `exclude` হলে এই round-এ payment আছে; বিজয়ী বাছাই:
```sql
-- n = array_length(v_eligible,1); bias ছাড়া index
loop
  v_rand := ('x' || encode(extensions.gen_random_bytes(4), 'hex'))::bit(32)::bigint;
  exit when v_rand < (4294967296 / n) * n;
end loop;
v_winner := v_eligible[(v_rand % n) + 1];
```
  `cancel_draw`: শুধু `drawn` round যেটার `number` কমিটির সর্বোচ্চ drawn number, `drawn_at > now() - interval '24 hours'`, `cancel_count = 0`; winner/eligible `cancelled_draws`-এ কপি করে round খালি করো, `finished` হলে `running`। `mark_payout`: শুধু `drawn` round।
- [ ] **Step 4:** migrate + test → সব `ok`।
- [ ] **Step 5: Commit** `feat(db): server-side fair draw with one-time cancel`

### Task 7: হস্তান্তর, ম্যানেজার বদল, block আর reset-এর অনুমতি

**Files:**
- Create: `supabase/migrations/20261209000600_admin_ops.sql`, `supabase/tests/06_admin_ops.sql`

**Interfaces:**
- Consumes: Task 3–6।
- Produces: table `share_transfers(id, share_id, from_member, to_member, at, by)`; RPC `transfer_share(p_share uuid, p_to_member uuid) returns void` (manager); `admin_set_manager(p_committee uuid, p_member uuid) returns void` আর `set_committee_blocked(p_committee uuid, p_blocked bool) returns void` — দুটোই শুধু `service_role`-এর জন্য `grant execute` (admin panel); `can_manager_reset_password(p_committee uuid, p_user uuid) returns boolean`।

- [ ] **Step 1: Failing test লেখো** — assert:
  - জেতা share হস্তান্তর → `shares.member_id` নতুন, কিন্তু `rounds.winner_member_id` পুরনো থাকে; `share_transfers`-এ সারি।
  - offline/approved না এমন সদস্যকে হস্তান্তর → `NOT_MEMBER`।
  - `authenticated` হিসেবে `admin_set_manager` → permission denied; admin_db হিসেবে → নতুন `committees.manager_id` আর role বদল, পুরনো ম্যানেজার `member`।
  - blocked কমিটিতে `draw_round`, `record_payment`, `request_join` → `COMMITTEE_BLOCKED`; `select` তবু চলে।
  - `can_manager_reset_password`: user শুধু এই কমিটিতে, email যাচাই নেই → true; অন্য কারো কমিটিতেও আছে → false; `email_verified = true` → false; caller ম্যানেজার না → false।
- [ ] **Step 2:** Run → FAIL।
- [ ] **Step 3: Implement** — উপরের Interfaces অনুযায়ী; `_assert_manager` আগেই blocked চেক করে (Task 3), তাই এখানে শুধু `request_join`-এ যোগ নিশ্চিত করো।
- [ ] **Step 4:** migrate + test → সব `ok`।
- [ ] **Step 5: Commit** `feat(db): share transfer, admin manager change, block, reset rule`

### Task 8: Notification আর push

**Files:**
- Create: `supabase/migrations/20261209000700_notifications.sql`, `supabase/tests/07_notifications.sql`, `supabase/functions/send-push/index.ts` (মেস ম্যানেজার থেকে কপি করে বদলানো)

**Interfaces:**
- Produces: table `notifications(id, user_id, committee_id, kind text, data jsonb, created_at, read_at)`; RPC `mark_notifications_read(p_ids uuid[]) returns void`; push hook `public._push(ids uuid[])` (মেস ম্যানেজারের মতো pg_net → `send-push`, `x-push-secret`)।
- `kind` আর কে পায় (spec §11): `join_request` (manager), `join_approved` / `join_rejected` (ওই user), `payment_recorded` (share-এর মালিক), `draw_excluded` (বাদ পড়া share-এর মালিক), `draw_result` (সব approved user), `draw_cancelled` (সবাই), `date_changed` (সবাই), `payout_given` (বিজয়ী), `reminder_due` (বাকি থাকা share-এর মালিক, ড্রয়ের ২ দিন আগে আর ড্রয়ের দিন), `draw_today` (সবাই, ড্রয়ের দিন)। App-ছাড়া সদস্য (`user_id null`) কিছু পায় না।

- [ ] **Step 1: Failing test লেখো** — Task 6-এর মতো কমিটি বানিয়ে, প্রতিটা ঘটনার পর `notifications`-এ ঠিক user আর `kind` আছে কিনা: join → manager-এর `join_request`; approve → `join_approved`; payment → `payment_recorded`; exclude নিয়মে draw → বাদ পড়া share-এর মালিকের `draw_excluded` আর সবার `draw_result`; `set_round_date` → `date_changed`; `public._send_reminders(date '…')` ডাকলে বাকি থাকাদের `reminder_due` আর সবার `draw_today`।
- [ ] **Step 2:** Run → FAIL।
- [ ] **Step 3: Implement** — RPC-গুলোর ভেতরে সরাসরি `insert into notifications` (trigger না, কারণ কোন ঘটনা তা RPC জানে); `_send_reminders(p_today date)` + pg_cron `'0 3 * * *'` (= সকাল ৯টা ঢাকা) যেটা `_send_reminders((now() at time zone 'Asia/Dhaka')::date)` ডাকে; insert-এর পর `_push`। `send-push/index.ts`: `CATEGORY` আর লেখার map নতুন `kind`-এ বদলাও, বাংলা লেখা spec §11/design canvas অনুযায়ী (যেমন `draw_result`: শিরোনাম `"{n} ড্রয়ের ফল"`, লেখা `"{label} পেয়েছেন {pot} ৳"`)।
- [ ] **Step 4:** migrate + test → সব `ok`। `send-push` deploy করে একটা device token দিয়ে হাতে একটা push পাঠিয়ে দেখো (মালিকের Firebase project লাগবে; না থাকলে এই step বাকি রেখে বলো)।
- [ ] **Step 5: Commit** `feat(db): notifications, reminders and push`

### Task 9: Activity log, RLS, grant আর realtime

**Files:**
- Create: `supabase/migrations/20261209000800_activity.sql`, `supabase/migrations/20261209000900_rls_grants.sql`, `supabase/tests/08_rls.sql`

**Interfaces:**
- Produces: table `activity_log(id, committee_id, actor_id, table_name, row_id, action, old_data jsonb, new_data jsonb, created_at)` — শুধু ম্যানেজার পড়ে; trigger `committees, committee_members, shares, rounds, payments, cancelled_draws, share_transfers`-এ। Realtime publication-এ `rounds`, `payments`, `notifications`।
- **পড়ার নিয়ম:** `committees, committee_members, shares, rounds, cancelled_draws, payment_log, share_transfers` → `is_committee_member(committee_id)`; `payments` → সদস্য পড়ে, কিন্তু `txn_id`/`note` শুধু ম্যানেজার আর share-এর মালিক (তাই সদস্যদের জন্য view `payments_public` without those columns; base table-এর select policy = manager অথবা share-এর মালিক); `notifications` → নিজের; `profiles` → নিজের, আর একই কমিটির সদস্যের শুধু `id, full_name, avatar_url` (view `member_profiles`)। **সরাসরি insert/update/delete কোনো table-এ authenticated-এর নেই** (সব RPC দিয়ে), শুধু `device_tokens` নিজের সারি।

- [ ] **Step 1: Failing test লেখো** — assert: d (বাইরের) কোনো কমিটি table-এ ০ সারি দেখে; b pending অবস্থায় ০ সারি; c (সদস্য) `payments`-এ শুধু নিজের share-এর সারি দেখে কিন্তু `payments_public`-এ সব; c `profiles`-এ a-এর ফোন দেখে না; c `insert into rounds` → permission denied; c `activity_log` ০ সারি, a দেখে; মেস ম্যানেজারের মতো সব table-এ RLS চালু (`select count(*) from pg_tables where schemaname='public' and not rowsecurity` = 0)।
- [ ] **Step 2:** Run → FAIL।
- [ ] **Step 3: Implement** — policy আর grant উপরের নিয়মে; `alter publication supabase_realtime add table …`।
- [ ] **Step 4:** migrate + **সব** test → সব `ok`।
- [ ] **Step 5: Commit** `feat(db): activity log, RLS, grants, realtime`

### Task 10: Edge Function — password reset আর email

**Files:**
- Create: `supabase/functions/manager-reset-password/index.ts`, `supabase/functions/email-code/index.ts`, table `email_codes` আর RPC `change_my_phone` migration `20261209000950_auth_extras.sql`, test `supabase/tests/09_auth_extras.sql`

**Interfaces:**
- `manager-reset-password` (JWT চালু): body `{committee_id, user_id}` → caller-এর JWT দিয়ে `can_manager_reset_password` ডাকে; false হলে 403 `RESET_NOT_ALLOWED`; true হলে ৮ অক্ষরের অস্থায়ী password (`ABCDEFGHJKMNPQRSTUVWXYZ23456789`), `auth.admin.updateUserById(user_id, {password})`, `auth.admin.signOut` সব session, `profiles.must_change_password = true`, `activity_log`-এ সারি; ফেরত `{temp_password}`।
- `email-code` (reset-এর জন্য JWT ছাড়া, verify-এর জন্য JWT সহ): actions
  - `{"action":"send_verify","email"}` (JWT) → ৬ অঙ্কের code `email_codes`-এ hash করে, ১০ মিনিট, SMTP (Resend) দিয়ে পাঠায়।
  - `{"action":"confirm_verify","code"}` (JWT) → মিললে `profiles.email, email_verified = true`।
  - `{"action":"send_reset","phone"}` → ফোনের user-এর verified email থাকলে code পাঠায়; না থাকলেও একই `{ok:true}` ফেরত (কোন নম্বরে email আছে তা ফাঁস না করতে)।
  - `{"action":"confirm_reset","phone","code","new_password"}` → মিললে password বদল + সব session logout।
  - code-এ ৫ বার ভুল হলে বাতিল।
- RPC `change_my_phone(p_new_phone text) returns void` — নতুন নম্বর normalize, অন্য account-এ থাকলে `PHONE_TAKEN`; `profiles.phone` বদল। (Password যাচাই app করে আগে `signInWithPassword` দিয়ে; auth email বদলানো এই RPC-র পরে app-এর `updateUser({email})` দিয়ে — Confirm email বন্ধ তাই সাথে সাথে হয়।)

- [ ] **Step 1: Failing SQL test** — `09_auth_extras.sql`: `change_my_phone` ভিন্ন আকারে নিজের নম্বর → চলে; অন্যের নম্বর → `PHONE_TAKEN`; `email_codes` table-এ authenticated-এর কোনো access নেই।
- [ ] **Step 2:** Run → FAIL; implement migration; Run → PASS।
- [ ] **Step 3:** দুটো function লেখো; `supabase functions deploy manager-reset-password` আর `email-code --no-verify-jwt` (ভেতরে action অনুযায়ী JWT চেক)।
- [ ] **Step 4: হাতে যাচাই (curl):** ম্যানেজার token দিয়ে অনুমোদিত user → `200 {temp_password}`, তারপর সেই password-এ login চলে আর `must_change_password = true`; অন্য কমিটিতেও থাকা user → `403`। `send_reset` অজানা নম্বরে → `200 {ok:true}`। ফলাফল README-তে লিখে রাখো।
- [ ] **Step 5: Commit** `feat(auth): manager reset and email code functions`

### Task 11: Admin panel-এর table আর README

**Files:**
- Create: `supabase/migrations/20261209001000_admin_panel.sql`, `supabase/README.md`

**Interfaces:**
- Produces (মেস ম্যানেজারের `*_admin.sql`, `*_admin_panel.sql`, `*_admin_broadcast.sql`, `*_admin_audit_log.sql`, `*_admin_app_control.sql`, `*_admin_team.sql` থেকে কপি করে ছাঁটা): `admin_roles`, `admins`, `has_permission(text)`, `is_admin()`, `app_config` (সাথে `support_whatsapp text`, `support_email text`), `broadcasts`, `admin_audit_log`। সাথে `deletion_requests` আর মেস ম্যানেজারের ৩০ দিনের purge cron, কিন্তু নিয়ম বদলে: কোনো `running` কমিটির ম্যানেজার হলে `request_account_deletion()` → `SOLE_MANAGER`; মোছা user-এর `committee_members` সারি থাকে `display_name = 'সাবেক সদস্য'`, `user_id = null`। বাদ: tickets, reports, manager↔admin chat। অনুমতির তালিকা: `committees.view, users.view, users.reset_password, committees.block, committees.set_manager, broadcast, app_control, audit.view, admins.manage`।

- [ ] **Step 1: Failing test** — `10_admin.sql`: `is_admin()` সাধারণ user-এ false; seed করা Super Admin role-এ সব অনুমতি; `app_config` সারি ১টা, authenticated পড়তে পারে, লিখতে পারে না।
- [ ] **Step 2:** Run → FAIL; migration লেখো; Run → PASS।
- [ ] **Step 3:** `supabase/README.md` মেস ম্যানেজারের ধাঁচে: migration তালিকা, RPC তালিকা (কে ডাকতে পারে), hint তালিকা, dashboard setup (Confirm email বন্ধ, SMTP, প্রথম Super Admin-এর SQL, push secret, cron)।
- [ ] **Step 4:** সব test আবার → সব `ok`।
- [ ] **Step 5: Commit** `feat(db): admin panel tables and backend README`

---

## Plan ২ ও ৩ (পরে লেখা হবে)

- **Plan ২ — Flutter app:** মেস ম্যানেজারের `apps/mobile` কাঠামো (Riverpod, go_router, easy_localization, theme, gate/force update) থেকে; ২৪টা screen design canvas-এর "সব স্ক্রিন · B1 + ডোনাট" page অনুযায়ী; ডোনাট চাকার animation (ফল সার্ভার থেকে, Realtime-এ সবার ফোনে)।
- **Plan ৩ — Admin panel:** মেস ম্যানেজারের `apps/admin` থেকে, spec §13-এর screen।
