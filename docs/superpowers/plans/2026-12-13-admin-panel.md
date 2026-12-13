# Super Admin Panel — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** মালিক ও তাঁর টিম `https://imamhossenbu.github.io/draw-manager/admin/` থেকে কমিটি/ইউজার দেখা, block, অস্থায়ী পাসওয়ার্ড, broadcast, app control, audit ও টিম চালাতে পারবেন; অ্যাপে notification তালিকা আসবে।

**Architecture:**
- Server: পাঁচটা নতুন migration (`20261213000200`–`20261213000600`), প্রতিটার pgTAP-ধাঁচের test (`supabase/tests/16_`–`20_`) migration-টা নিজের rollback-হওয়া transaction-এ `\ir` করে চালায় (দৈনিক কিস্তির মতো) — লাইভ না ছুঁয়েই TDD। একটা নতুন Edge Function `admin-reset-password`।
- Panel: `apps/admin` — Next.js static export, `basePath: '/draw-manager/admin'`, ব্রাউজারে supabase-js; সব অনুমতি RPC-তে যাচাই। `pages.yml` build করে `_site/admin/`-এ বসায়।
- App: `features/notifications`-এ তালিকা screen + হোমে ঘণ্টা; version 1.1.0+2।

**Tech Stack:** Postgres plpgsql; Deno Edge Function; Next.js 16 (App Router, `output: 'export'`), React 19, TypeScript, Tailwind v4, `@supabase/supabase-js` 2, `@tanstack/react-query` 5, `motion`, `lucide-react`, Vitest + Testing Library; Flutter + Riverpod + go_router + easy_localization।

**Spec:** [docs/superpowers/specs/2026-12-13-admin-panel-design.md](../specs/2026-12-13-admin-panel-design.md) (মালিক অনুমোদন ২০২৬-১২-১৩)। মূল: [2026-12-09-draw-manager-design.md](../specs/2026-12-09-draw-manager-design.md) §3, §12, §13।

## Global Constraints

**নিরাপত্তা**
- কোনো service_role key / secret ব্রাউজার, `apps/admin` বা repo-তে নয়। Panel শুধু `NEXT_PUBLIC_SUPABASE_URL` ও `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` ব্যবহার করে।
- প্রতিটা নতুন RPC: `security definer`, `set search_path = ''`, প্রথম লাইনে `perform public._require_permission('<key>')` (dashboard/নিজের তথ্য: `is_admin()` যাচাই, নইলে `NOT_ADMIN`), `revoke execute … from public, anon` ও `grant execute … to authenticated, service_role`।
- প্রতিটা লেখার RPC `public._audit(action, target_type, target_id, detail)` লেখে। অস্থায়ী পাসওয়ার্ড কোথাও সংরক্ষণ/log হয় না।
- Panel শুধু পড়ে কিস্তি/ড্র; ড্র, কিস্তি লেখা, তারিখ বদলের কোনো RPC panel ডাকে না।

**নতুন permission ও hint code (ঠিক এগুলো)**
- নতুন permission key: `users.block` (মোট ১০টা key)।
- নতুন hint: `USER_BLOCKED`, `SELF_TARGET`, `ADMIN_TARGET`, `PERMISSION_ESCALATION`, `ROLE_IN_USE`, `NOT_APP_USER`, `ALREADY_ADMIN`, `BAD_VERSION`, `MIN_ABOVE_LATEST`, `BAD_TARGET`, `NO_AUDIENCE`। বিদ্যমান: `NOT_AUTH`, `NOT_ADMIN`, `NO_PERMISSION`, `NOT_FOUND`, `NOT_MEMBER`, `ROLE_LOCKED`, `LAST_SUPER_ADMIN`।
- নতুন notification kind: `broadcast`; data: `{"title": text, "body": text, "broadcast_id": uuid}`, `committee_id` null।

**তালিকা RPC-র আকার**
- সব তালিকা RPC `p_limit int default 25, p_offset int default 0` নেয় (limit ১–১০০-এ clamp), ফেরায় `jsonb {"rows": [...], "total": int}`। সময় ISO timestamptz, তারিখ `yyyy-MM-dd`; ফরম্যাট client-এ।

**Panel**
- লেখা সব বাংলায়; Anek Bangla (`next/font/google`, subsets `bengali`,`latin`); সংখ্যা বাংলা অঙ্কে, টাকা `৳১০,০০০`, সময় Asia/Dhaka।
- Design token ডাউনলোড সাইট থেকে: `--teal #0F8A80`, `--teal-dark #0B6B63`, `--bg #F4F7F7`, `--band #E7F1F0`, `--ink #0F2A28`, `--muted #44605D`, `--soft #5A716E`, `--line #DCE7E6`; status: সবুজ `#15803D`, হলুদ `#B45309`, লাল `#B91C1C`, ধূসর `#64748B`।
- Layout: sidebar ২৪০px (≥১০২৪px), icon-only ৭২px (৭৬৮–১০২৩px), <৭৬৮px drawer; content max ১২৮০px; টেবিল সারি ৪৮px; touch target ≥৪৪px; ফোনে টেবিল → কার্ড।
- Native `alert/confirm/prompt`, browser default select/date input নয়; নিজের component।
- Confirm dialog: শিরোনামে বস্তুর নাম, body-তে কী হবে, বোতামে ক্রিয়া-শব্দ। Typed confirm (ফোন/নাম টাইপ): ইউজার block, অ্যাডমিন সরানো, role মোছা।
- `prefers-reduced-motion` মানা। Toast topbar-এর নিচে।
- বিস্তারিত পেজ query string দিয়ে (`/committees/view?id=`, `/users/view?id=`); dynamic segment নয়।

**App**
- stock Flutter widget নয় (`test/no_stock_widgets_test.dart`), রং `context.palette`, motion `lib/core/motion.dart`, লেখা translation file-এ, error `friendlyError()`।

**Test, commit, লাইভ**
- `scripts/db-test.sh` সব ফাইল সবুজ; `apps/admin`: `npm run lint && npm test && npm run build`; `apps/mobile`: `flutter analyze && flutter test`।
- প্রতিটা task শেষে commit (branch `admin-panel`), শেষে attribution লাইন।
- লাইভে migration, function deploy, Super Admin bootstrap, push — শুধু Task 17-এ, মালিকের স্পষ্ট OK নিয়ে।

## Review Focus

1. **Blocked অ্যাডমিন** — block হওয়া অ্যাডমিনের panel session আগে থেকে খোলা থাকলেও পরের RPC `USER_BLOCKED`/`NOT_ADMIN` দেয়, panel তাকে login-এ ফেরায় (Task 1 test + Task 9 test)।
2. **ফোন যেকোনো ফরম্যাটে** — `০১৭১২-৩৪৫৬৭৮`, `+8801712345678`, `8801712345678`, `1712345678` সবই login, ইউজার খোঁজা ও অ্যাডমিন যোগে একই ইউজার খুঁজে পায় (Task 2, 5, 7 test)।
3. **খালি/বিশাল ডাটা** — কোনো কমিটি/ইউজার/broadcast নেই, এবং খোঁজার শব্দে `%`/`_` — empty state দেখায়, `%` wildcard হিসেবে কাজ করে না (Task 2 test: `p_q => '%'` শূন্য সারি)।
4. **অফলাইন সদস্য ও মোছা ইউজার** — `committee_members.user_id` null (অফলাইন/সাবেক সদস্য) থাকলে বিস্তারিত পেজ ভাঙে না, "অ্যাপ নেই" দেখায়; ম্যানেজার বদলের তালিকায় তারা আসে না (Task 2 test)।
5. **Session শেষ হয়ে যাওয়া** — token মেয়াদ শেষ/অন্য device থেকে logout হলে panel-এর পরের query `NOT_AUTH` পেয়ে login-এ পাঠায়, ফিরে এসে আগের পেজে যায় (`?next=`) (Task 9 test)।

---

## File Structure

```
supabase/migrations/
  20261213000200_admin_guards.sql        # block enforcement, users.block, target guards
  20261213000300_admin_reads.sql         # dashboard, committees, users read RPCs
  20261213000400_admin_writes.sql        # user block/logout, app config, audit list, reset helpers
  20261213000500_broadcast.sql           # broadcast kind, send/list/audience, mark_all_read
  20261213000600_admin_team.sql          # team + roles RPCs
supabase/tests/16_admin_guards.sql … 20_admin_team.sql
supabase/functions/admin-reset-password/index.ts
supabase/functions/send-push/text.ts (+ text.test.ts)    # broadcast text
scripts/bootstrap-super-admin.sh
apps/admin/   (spec §৫-এর গাছ হুবহু)
.github/workflows/pages.yml
apps/mobile/lib/features/notifications/{notification_models,notification_repository,notification_providers,notifications_screen}.dart
apps/mobile/lib/features/home/home_screen.dart, lib/router.dart, push_service.dart, assets/translations/{bn,en}.json, pubspec.yaml
```

Test ফাইলের শুরু (প্রতিটা server task):
```sql
\ir _helpers.sql
set client_min_messages = warning;
\ir ../migrations/20261213000200_admin_guards.sql   -- এবং এই task পর্যন্ত বাকি নতুন migration
reset client_min_messages;
```
শেষে `rollback;`। Admin বসানো `10_admin.sql`-এর মতো `insert into public.admins …` দিয়ে, `pg_temp.as_admin_db()` থেকে।

---

### Task 1: Block সার্ভারে কার্যকর, `users.block`, target guard

**Files:**
- Create: `supabase/migrations/20261213000200_admin_guards.sql`
- Test: `supabase/tests/16_admin_guards.sql`
- Modify: `supabase/tests/10_admin.sql` (Super Admin-এর permission সংখ্যা ৯ → ১০; লাইন `cardinality(...) = 9`)

**Interfaces:**
- Produces:
  - `admin_permission_keys()` → ১০টা key, শেষে `'users.block'`; Super Admin role-এর `permissions` আপডেট।
  - `_require_auth()` blocked প্রোফাইলে `raise … using hint = 'USER_BLOCKED'` (বার্তা `'আপনার অ্যাকাউন্ট বন্ধ করা হয়েছে'`); `security definer` করা হবে যাতে RLS-নির্ভর না হয়।
  - `is_admin()`, `has_permission(text)`: `profiles.is_blocked` false শর্ত যোগ।
  - `_is_super() returns boolean` (caller সক্রিয় Super Admin) — revoke from public/anon/authenticated।
  - `_guard_user_target(p_user uuid) returns void`: `p_user = auth.uid()` → `SELF_TARGET`; target সক্রিয়/নিষ্ক্রিয় যেকোনো `admins` সারি এবং caller `_is_super()` নয় → `ADMIN_TARGET`; target profile নেই → `NOT_FOUND`। revoke from public/anon/authenticated।
  - `_set_user_blocked(p_user uuid, p_blocked boolean) returns void` (internal): `profiles.is_blocked`, `auth.users.banned_until` (`now() + interval '100 years'` / null), blocked হলে `_revoke_user_sessions(p_user)`।

- [ ] **Step 1: Write the failing test** — `16_admin_guards.sql`: ইউজার a (Super Admin), s (Support role: `users.view, users.reset_password, users.block`), b, c। assertions:
  - `cardinality(admin_permission_keys()) = 10` and `'users.block' = any(...)`; Super Admin role-এ ১০টা।
  - b blocked (`_set_user_blocked(b, true)` db owner হিসেবে) → as b: `fails('select public.request_account_deletion()', 'USER_BLOCKED', …)`; `(select banned_until from auth.users where id=b) > now() + interval '50 years'`।
  - s blocked → as s: `not is_admin()` and `not has_permission('users.view')`।
  - unblock → `banned_until is null`, b-র RPC আবার চলে।
  - as s: `_guard_user_target(s)` → `SELF_TARGET`; `_guard_user_target(a)` → `ADMIN_TARGET`; `_guard_user_target(b)` চলে। as a: `_guard_user_target(s)` চলে। (internal function — test-এ `pg_temp.as_admin_db()`-এ `set_config('request.jwt.claims', …)` দিয়ে caller বসিয়ে ডাকা; `as_user` + `set local role postgres` নয়)।
  - বিদ্যমান `auth.sessions`-এ b-র একটা সারি ঢুকিয়ে block → সারি মুছে গেছে।
- [ ] **Step 2: Run** `scripts/db-test.sh 2>&1 | grep -A3 16_admin` → FAIL (`admin_permission_keys` ৯)।
- [ ] **Step 3: Implement** migration-টা উপরের Interfaces অনুযায়ী। `admin_roles.permissions` check constraint নতুন key-সহ আবার বসাতে হবে (constraint function-নির্ভর, function বদলালেই চলে — `update admin_roles set permissions = admin_permission_keys() where is_locked` করার আগে locked-trigger সাময়িক `alter table … disable trigger admin_roles_protect`, পরে enable)।
- [ ] **Step 4: Run** `scripts/db-test.sh` → সব ফাইল সবুজ (10_admin সহ)।
- [ ] **Step 5: Commit** `feat(db): enforce user block on the server, users.block permission, admin target guards`

---

### Task 2: পড়ার RPC — dashboard, কমিটি, ইউজার

**Files:**
- Create: `supabase/migrations/20261213000300_admin_reads.sql`
- Test: `supabase/tests/17_admin_reads.sql`

**Interfaces:**
- Consumes: Task 1।
- Produces (সব `jsonb` ফেরায়):
  - `admin_dashboard()` (শুধু `is_admin()`): `{committees_total, users_total, committees_running, draws_this_month, daily:[{day:'yyyy-MM-dd', users:int, committees:int}] (শেষ ৩০ দিন, Asia/Dhaka, শূন্য দিনও), recent_draws:[{committee_id, committee_name, number, winner_label, pot, drawn_at}] (১০টা)}`। `draws_this_month` = এই Dhaka মাসে `rounds.drawn_at` থাকা সারি।
  - `admin_list_committees(p_q text, p_status text, p_mode text, p_blocked boolean, p_limit int, p_offset int)` [`committees.view`] → rows `{id, name, join_code, status, kisti_mode, is_blocked, manager_id, manager_name, manager_phone, members, shares, rounds_drawn, rounds_total, created_at}`; `p_q` মেলে নাম (ilike, `%`/`_` escape), join_code (upper, exact prefix), ম্যানেজারের ফোন (`normalize_phone`-এ সফল হলে exact); order `created_at desc`।
  - `admin_committee(p_id uuid)` [`committees.view`] → `{committee:{id,name,join_code,status,kisti_mode,installment,draw_amount,cadence,cadence_value,unpaid_rule,is_blocked,created_at,started_at,manager_id,manager_name,manager_phone}, members:[{id,user_id,display_name,phone,role,status,has_app:boolean,shares:[{id,label}]}], rounds:[{id,number,scheduled_date,status,pot,winner_label,drawn_at,payout_given_at,payout_method}], cancelled:[{id,round_number,winner_label,drawn_at,cancelled_at,reason}], manager_candidates:[{user_id,display_name,phone}]}`; নেই → `NOT_FOUND`। `manager_candidates` = approved, `user_id` not null, বর্তমান ম্যানেজার বাদে, profile blocked নয়।
  - `admin_committee_payments(p_id uuid, p_round uuid)` [`committees.view`] → `{mode, period_from, period_to, rows:[{share_id,label,member_name,paid:boolean,amount,paid_on,method,days_paid,days_total}]}` — per_draw: `days_*` null; daily: মেয়াদের দিন গণনা `14_daily`-এর বিদ্যমান মেয়াদ-নিয়ম/helper দিয়ে (নতুন হিসাব লিখবে না)।
  - `admin_committee_activity(p_id uuid, p_limit int default 50)` [`committees.view`] → `[{id, actor_name, table_name, action, old_data, new_data, created_at}]`।
  - `admin_list_users(p_q text, p_blocked boolean, p_managers boolean, p_deleting boolean, p_limit int, p_offset int)` [`users.view`] → rows `{id, full_name, phone, email, email_verified, avatar_url, is_blocked, is_admin, committees, managing, deletion_requested, created_at}`; `p_q`: ফোন normalize সফল হলে exact phone, নইলে নাম ilike (escaped)।
  - `admin_user(p_id uuid)` [`users.view`] → `{profile:{id,full_name,phone,email,email_verified,avatar_url,is_blocked,must_change_password,created_at}, admin:{role_name,is_super,disabled_at}|null, committees:[{committee_id,name,status,role,member_status,shares}], managed_active:[{id,name}], last_seen, app_version, deletion:{requested_at,purge_after}|null}`। `last_seen`/`app_version` = সর্বশেষ `device_tokens.updated_at`।

- [ ] **Step 1: Write the failing test** — বীজ: `10_admin.sql`-এর মতো একটা running (b ম্যানেজার, m সদস্য, একটা অফলাইন সদস্য `add_offline_member`) আর একটা setup কমিটি; একটা daily কমিটি `14_daily`-এর মতো। assertions:
  - as b (অ্যাডমিন নয়): `admin_dashboard()` → `NOT_ADMIN`; `admin_list_committees(...)` → `NOT_ADMIN`।
  - as s (`users.view` আছে, `committees.view` নেই): `admin_list_committees` → `NO_PERMISSION`; `admin_list_users` চলে।
  - as a: `(admin_dashboard()->>'committees_total')::int = 3`, `jsonb_array_length(->'daily') = 30`।
  - `admin_list_committees('চলমান', …)->>'total' = '1'`; join_code দিয়ে ১; `p_q => '%'` → total 0; `p_status => 'setup'` → ১; limit 1 offset 1 → rows ১টা, total ৩।
  - `admin_committee(running)`: অফলাইন সদস্যের `has_app = false`; `manager_candidates`-এ m আছে, অফলাইন ও b নেই; অজানা uuid → `NOT_FOUND`।
  - `admin_committee_payments` daily কমিটিতে `days_total` = মেয়াদের দিন সংখ্যা; per_draw-এ `days_total is null`।
  - `admin_list_users('০১৮১২-৯৯০০১১', …)` → b; `admin_list_users('8801812990011')` → b; `admin_user(b)->'managed_active'`-এ running কমিটি।
- [ ] **Step 2: Run** → FAIL (function নেই)।
- [ ] **Step 3: Implement** migration। `like` escape: `replace(replace(replace(q,'\','\\'),'%','\%'),'_','\_')`।
- [ ] **Step 4: Run** `scripts/db-test.sh` → সব সবুজ।
- [ ] **Step 5: Commit** `feat(db): admin read RPCs for dashboard, committees and users`

---

### Task 3: লেখার RPC — ইউজার block/logout, পাসওয়ার্ড রিসেট helper, app config, audit

**Files:**
- Create: `supabase/migrations/20261213000400_admin_writes.sql`
- Test: `supabase/tests/18_admin_writes.sql`

**Interfaces:**
- Consumes: Task 1 (`_guard_user_target`, `_set_user_blocked`)।
- Produces:
  - `admin_set_user_blocked(p_user uuid, p_blocked boolean) returns void` [`users.block`] → guard, `_set_user_blocked`, audit `user.block`/`user.unblock`।
  - `admin_logout_everywhere(p_user uuid) returns void` [`users.reset_password`] → guard, `_revoke_user_sessions`, audit `user.logout_all`।
  - `admin_check_password_reset(p_user uuid) returns void` [`users.reset_password`] → শুধু guard (কোনো পরিবর্তন নয়)।
  - `admin_finish_password_reset(p_user uuid) returns void` [`users.reset_password`] → guard, `must_change_password = true`, `_revoke_user_sessions`, audit `user.password_reset` (detail `{}`)।
  - `admin_app_config() returns jsonb` [`app_control`] → সব কলাম + `updated_by_name`।
  - `admin_update_app_config(p_latest_version text, p_min_version text, p_soft_update boolean, p_maintenance boolean, p_maintenance_message text, p_maintenance_until timestamptz, p_support_whatsapp text, p_support_email text, p_privacy_url text, p_terms_url text) returns void` [`app_control`] → version `^\d+\.\d+\.\d+$` নয় → `BAD_VERSION`; min > latest (সংখ্যা হিসেবে তুলনা, `string_to_array(v,'.')::int[]`) → `MIN_ABOVE_LATEST`; `updated_by = auth.uid()`; audit `app_config.update` detail = বদলানো কলামগুলোর `{col:{from,to}}`।
  - `admin_list_audit(p_admin uuid, p_action text, p_from date, p_to date, p_limit int, p_offset int)` [`audit.view`] → rows `{id, admin_id, admin_name, action, target_type, target_id, target_label, detail, created_at}`; `target_label` = কমিটির নাম / ইউজারের নাম / role-এর নাম (target_type অনুযায়ী), নইলে null; তারিখ Asia/Dhaka দিন ধরে, দুই প্রান্তসহ।
  - `admin_audit_admins() returns jsonb` [`audit.view`] → `[{id, name}]` (audit-এ আছে এমন অ্যাডমিন)।

- [ ] **Step 1: Write the failing test** — assertions:
  - as s (`users.block`): `admin_set_user_blocked(b, true)` → b blocked, audit-এ `user.block` সারি `admin_id = s`; `admin_set_user_blocked(a, true)` → `ADMIN_TARGET`; `admin_set_user_blocked(s, true)` → `SELF_TARGET`।
  - as c (অ্যাডমিন নয়) → `NOT_ADMIN`।
  - `admin_finish_password_reset(b)` → `must_change_password` true, b-র `auth.sessions` শূন্য, audit detail `= '{}'`।
  - as a: `admin_update_app_config('1.2', …)` → `BAD_VERSION`; `('1.0.0','1.1.0', …)` → `MIN_ABOVE_LATEST`; `('1.10.0','1.9.0', …)` চলে (সংখ্যায় তুলনা); audit detail-এ `latest_version.from = '1.0.0'`।
  - `admin_list_audit(null,'user.block',null,null,25,0)->>'total' = '1'` এবং `target_label = 'রহিম'`।
- [ ] **Step 2: Run** → FAIL।
- [ ] **Step 3: Implement** migration।
- [ ] **Step 4: Run** `scripts/db-test.sh` → সব সবুজ।
- [ ] **Step 5: Commit** `feat(db): admin user actions, app config and audit RPCs`

---

### Task 4: Broadcast (DB + push text)

**Files:**
- Create: `supabase/migrations/20261213000500_broadcast.sql`
- Test: `supabase/tests/19_broadcast.sql`
- Modify: `supabase/functions/send-push/text.ts`, `supabase/functions/send-push/text.test.ts`

**Interfaces:**
- Produces:
  - `notifications_kind_check`: `20261212000100_daily_kisti.sql:154`-এর তালিকা + `'broadcast'`।
  - `admin_broadcast_audience(p_target text, p_committee_ids uuid[]) returns int` [`broadcast`]: `all` = blocked নয় এমন সব profile; `managers` = setup/running কমিটির `manager_id` (distinct, blocked নয়); `committees` = দেওয়া কমিটিগুলোর approved app-সদস্য (distinct, blocked নয়); অন্য target বা `committees`-এ খালি তালিকা → `BAD_TARGET`।
  - `admin_pick_committees(p_q text) returns jsonb` [`broadcast`] → `[{id,name,join_code}]` ২০টা।
  - `admin_send_broadcast(p_title text, p_body text, p_target text, p_committee_ids uuid[]) returns jsonb` [`broadcast`] → audience শূন্য → `NO_AUDIENCE`; `broadcasts` সারি (`sent_at = now()`, `sent_count`), প্রতিটা প্রাপকের জন্য `notifications(user_id, committee_id null, kind 'broadcast', data {title, body, broadcast_id})` এক `insert … select`-এ (বিদ্যমান trigger push পাঠায়); audit `broadcast.send` detail `{target, count}`; ফেরায় `{id, sent_count}`।
  - `admin_list_broadcasts(p_limit int, p_offset int)` [`broadcast`] → rows `{id,title,body,target,committee_count,sent_count,created_by_name,sent_at}`।
  - `mark_all_notifications_read() returns void` (authenticated, নিজের সব unread)।
  - `text.ts`: `kind === 'broadcast'` → `{title: data.title, body: data.body}` (body ১৭৮ অক্ষরের বেশি হলে কেটে `…`)।
- [ ] **Step 1: Write the failing tests**
  - SQL: as a: audience `all` = blocked নয় এমন ইউজার সংখ্যা; blocked b বাদ; `managers` = ১; `committees` ([running]) = ২; `('committees', '{}')` → `BAD_TARGET`; send `all` → `notifications where kind='broadcast'` সংখ্যা = audience, `broadcasts.sent_count` মেলে; as c: `mark_all_notifications_read()` → c-র unread ০, অন্যদের বদলায় না; as s (broadcast নেই) → `NO_PERMISSION`।
  - TS (`text.test.ts`): `textFor({kind:'broadcast', data:{title:'ঘোষণা', body:'x'.repeat(300)}})` → title `'ঘোষণা'`, body length ১৭৯ ও শেষে `'…'`।
- [ ] **Step 2: Run** `scripts/db-test.sh` ও `cd supabase/functions/send-push && deno test text.test.ts` → FAIL।
- [ ] **Step 3: Implement**।
- [ ] **Step 4: Run** দুটোই → PASS।
- [ ] **Step 5: Commit** `feat: admin broadcasts as notifications with push text`

---

### Task 5: টিম ও role RPC

**Files:**
- Create: `supabase/migrations/20261213000600_admin_team.sql`
- Test: `supabase/tests/20_admin_team.sql`

**Interfaces:**
- Produces (সব [`admins.manage`] ছাড়া `admin_me` বিদ্যমান):
  - `_my_permissions() returns text[]` (internal; locked হলে সব key)।
  - `admin_list_team() returns jsonb` → `[{user_id, full_name, phone, role_id, role_name, is_super, disabled_at, invited_by_name, created_at}]`।
  - `admin_list_roles() returns jsonb` → `[{id, name, description, is_locked, permissions, admin_count}]`।
  - `admin_add_admin(p_phone text, p_role uuid) returns uuid` → `normalize_phone` → profile নেই → `NOT_APP_USER`; ইতিমধ্যে `admins`-এ → `ALREADY_ADMIN`; target role locked আর caller super নয়, বা role-এর permission ⊄ `_my_permissions()` → `PERMISSION_ESCALATION`; blocked profile → `USER_BLOCKED`; `invited_by = auth.uid()`; audit `admin.add`।
  - `admin_update_admin(p_user uuid, p_role uuid, p_disabled boolean) returns void` → নিজে → `SELF_TARGET`; target বা নতুন role super/অতিরিক্ত permission আর caller super নয় → `PERMISSION_ESCALATION`; audit `admin.update` detail `{role:{from,to}, disabled:{from,to}}`।
  - `admin_remove_admin(p_user uuid) returns void` → একই guard; audit `admin.remove`।
  - `admin_save_role(p_id uuid, p_name text, p_description text, p_permissions text[]) returns uuid` → `p_id` null = নতুন; locked → `ROLE_LOCKED`; caller super নয় আর (`p_permissions ⊄ _my_permissions()` বা `p_id` caller-এর নিজের role) → `PERMISSION_ESCALATION`; অজানা key → বিদ্যমান check constraint error; audit `role.create`/`role.update`।
  - `admin_delete_role(p_id uuid) returns void` → locked → `ROLE_LOCKED`; ব্যবহৃত → `ROLE_IN_USE`; audit `role.delete`।
- [ ] **Step 1: Write the failing test** — a (super), t (role "Team lead": `admins.manage, users.view`), s (Support)। assertions:
  - as t: `admin_add_admin('01912345678', support_role)` (Support-এ `users.reset_password` আছে, t-র নেই) → `PERMISSION_ESCALATION`; একটা `users.view`-only role দিয়ে → চলে, audit `admin.add`।
  - as t: Super Admin role দিয়ে যোগ → `PERMISSION_ESCALATION`; নিজের role-এ `broadcast` যোগ → `PERMISSION_ESCALATION`; `admin_update_admin(t, …)` → `SELF_TARGET`।
  - as a: অজানা ফোন → `NOT_APP_USER`; একই ইউজার আবার → `ALREADY_ADMIN`; ব্যবহৃত role মোছা → `ROLE_IN_USE`; Super Admin role সম্পাদনা → `ROLE_LOCKED`; একমাত্র super a নিজেকে সরানো → `SELF_TARGET`।
  - `admin_list_roles()`-এ Support-এর `admin_count = 1`।
- [ ] **Step 2–4:** Run → FAIL; implement; `scripts/db-test.sh` → সব সবুজ।
- [ ] **Step 5: Commit** `feat(db): admin team and role management RPCs`

---

### Task 6: Edge Function `admin-reset-password`

**Files:**
- Create: `supabase/functions/admin-reset-password/index.ts`, `supabase/functions/admin-reset-password/handler.test.ts`

**Interfaces:**
- Consumes: Task 3 `admin_check_password_reset`, `admin_finish_password_reset`।
- Produces: `POST` body `{"user_id": uuid}` → `200 {"temp_password": "ABCD2345"}`; error: `401 UNAUTHENTICATED`, `400 BAD_REQUEST`, `403 {error: <RPC hint>}` (check RPC-এর hint হুবহু), `500 RESET_FAILED`। CORS `Access-Control-Allow-Origin: https://imamhossenbu.github.io` এবং local dev-এর জন্য `http://localhost:3000` (request-এর Origin মিললে সেটাই ফেরত)।
- ধাপ: caller client (anon key + caller-এর Authorization) → `admin_check_password_reset` → `tempPassword()` (`manager-reset-password`-এর হুবহু alphabet ও rejection sampling; ভাগ করে `_shared/temp_password.ts`-এ সরানো, দুই function import করে) → service client `auth.admin.updateUserById(user_id, {password})` → caller client `admin_finish_password_reset` → উত্তর। Handler-কে `handle(req, deps)` হিসেবে export, deps-এ client factory, যাতে test-এ fake দেওয়া যায়।
- [ ] **Step 1: Write the failing test** (`deno test`): fake deps দিয়ে — Authorization নেই → 401; `user_id: 'x'` → 400; check RPC `{hint:'ADMIN_TARGET'}` দিলে → 403 `{error:'ADMIN_TARGET'}` এবং `updateUserById` ডাকা হয়নি; সফল → 200, password ৮ অক্ষর `^[A-HJ-NP-Z2-9]{8}$`, finish একবার ডাকা; update ব্যর্থ → 500 এবং finish ডাকা হয়নি।
- [ ] **Step 2: Run** `deno test supabase/functions/admin-reset-password` → FAIL।
- [ ] **Step 3: Implement**; `manager-reset-password` `_shared` থেকে import করবে (আচরণ অপরিবর্তিত)।
- [ ] **Step 4: Run** → PASS।
- [ ] **Step 5: Commit** `feat(functions): admin-reset-password edge function`

---

### Task 7: `apps/admin` scaffold, lib, Supabase client

**Files:**
- Create: `apps/admin/{package.json,next.config.ts,tsconfig.json,eslint.config.mjs,postcss.config.mjs,vitest.config.ts,.env.example,.gitignore}`, `apps/admin/src/app/{layout.tsx,globals.css,not-found.tsx}`, `apps/admin/src/lib/{supabase.ts,phone.ts,format.ts,errors.ts,permissions.ts}`, `apps/admin/tests/lib/*.test.ts`

**Interfaces:**
- Produces:
  - `next.config.ts`: `output: 'export'`, `basePath: '/draw-manager/admin'`, `trailingSlash: true`, `images: { unoptimized: true }`।
  - `supabase: SupabaseClient` (`lib/supabase.ts`, `persistSession: true`, storageKey `dm-admin-auth`)।
  - `normalizePhone(input: string): string | null` → `'+8801XXXXXXXXX'` (বাংলা অঙ্ক, স্পেস/ড্যাশ, `+88`/`88`/`0`/শুধু ১০ অঙ্ক সব গ্রহণ; `apps/mobile/lib/core/phone.dart`-এর নিয়ম)। `phoneToEmail(phone: string): string` → `'8801XXXXXXXXX@phone.drawmanager.app'`।
  - `bnDigits(v: number|string): string`, `money(n: number): string` (`'৳১০,০০০'`, দক্ষিণ এশীয় গ্রুপিং নয় — হাজারে কমা, অ্যাপের `money()`-এর মতো), `fmtDate(iso: string): string` (`'১৩ ডিসেম্বর ২০২৬'`), `fmtDateTime(iso: string): string` (`'১৩ ডিসেম্বর ২০২৬, বিকাল ৩:০৫'`), `relTime(iso: string, now?: Date): string` (`'৫ মিনিট আগে'`), সব Asia/Dhaka।
  - `friendlyError(e: unknown): string` — hint → বাংলা (Global Constraints-এর সব hint + `NOT_AUTH`→'আবার লগইন করুন'), network error → 'ইন্টারনেট সংযোগ দেখুন', অজানা → 'কিছু একটা ভুল হয়েছে, আবার চেষ্টা করুন'। `isAuthError(e): boolean` (`NOT_AUTH`, `USER_BLOCKED`, `NOT_ADMIN`, JWT expired)।
  - `PERMISSIONS: {key: PermissionKey, label: string, help: string}[]` (১০টা, বাংলা); `type PermissionKey`।
- [ ] **Step 1: Write the failing tests** — `phone.test.ts`: `'০১৭১২-৩৪৫৬৭৮'`, `'+8801712345678'`, `'8801712345678'`, `'1712345678'` → `'+8801712345678'`; `'0171234'` → null; `'02912345678'` → null। `format.test.ts`: `money(10000) === '৳১০,০০০'`; `fmtDate('2026-12-13T18:30:00Z') === '১৪ ডিসেম্বর ২০২৬'` (Dhaka)। `errors.test.ts`: `{hint:'ADMIN_TARGET'}` → বাংলা বার্তায় 'অ্যাডমিন'; অজানা → সাধারণ বার্তা।
- [ ] **Step 2: Run** `cd apps/admin && npm test` → FAIL।
- [ ] **Step 3: Implement**; `layout.tsx` `<html lang="bn">`, Anek Bangla, `QueryClientProvider`; `globals.css`-এ Tailwind v4 `@theme`-এ Global Constraints-এর token।
- [ ] **Step 4: Run** `npm run lint && npm test && npm run build` → PASS, `out/index.html` আছে।
- [ ] **Step 5: Commit** `feat(admin): scaffold Next.js static admin app with shared lib`

---

### Task 8: UI kit

**Files:**
- Create: `apps/admin/src/components/ui/{button,input,select,badge,card,dialog,confirm-dialog,toast,table,pagination,empty-state,skeleton,stat-card,tabs,drawer,search-field,status-badge}.tsx`, `apps/admin/tests/ui/*.test.tsx`

**Interfaces:**
- Produces:
  - `Button({variant:'primary'|'secondary'|'ghost'|'danger', size?:'sm'|'md', loading?, icon?, …buttonProps})`।
  - `ConfirmDialog({open, title, body, confirmLabel, tone:'danger'|'default', typeToConfirm?: string, onConfirm: () => Promise<void>, onClose})` — `typeToConfirm` থাকলে ইনপুট মিল না হওয়া পর্যন্ত বোতাম বন্ধ; onConfirm চলার সময় loading, error হলে dialog-এর ভেতরে `friendlyError` দেখায়।
  - `useToast(): {success(msg), error(msg)}` + `<ToastViewport/>`।
  - `DataTable<T>({columns:{key, header, cell:(row:T)=>ReactNode, className?}[], rows:T[], loading, onRowClick?, empty: ReactNode, mobileCard:(row:T)=>ReactNode})` — <৭৬৮px-এ `mobileCard`।
  - `Pagination({page, pageSize, total, onPage})`, `SearchField({value, onChange, placeholder})` (৩০০ms debounce), `StatusBadge({tone:'green'|'amber'|'red'|'gray', children})`, `StatCard({label, value, hint?})`, `Tabs`, `Drawer`, `Skeleton`, `EmptyState({icon, title, body?, action?})`, `Select` (নিজের listbox, keyboard)।
- [ ] **Step 1: Write the failing tests** — ConfirmDialog: `typeToConfirm='01812990011'` দিলে ভুল লেখায় বোতাম disabled, ঠিক লেখায় enabled, ক্লিকে `onConfirm` একবার; onConfirm reject করলে dialog খোলা থাকে আর বার্তা দেখায়। DataTable: `rows=[]` ও `loading=false` → `empty` দেখায়; `loading` → skeleton সারি। Pagination: total ৫১, pageSize ২৫ → '৩ পাতার ১' লেখা।
- [ ] **Step 2–4:** Run → FAIL; implement (motion দিয়ে dialog/drawer animation, `useReducedMotion` মানা); `npm test` → PASS।
- [ ] **Step 5: Commit** `feat(admin): UI kit`

---

### Task 9: Login, AdminGate, AppShell, আমার অ্যাকাউন্ট

**Files:**
- Create: `apps/admin/src/features/auth/{use-session.ts,use-admin.ts,admin-gate.tsx,can.tsx,login-form.tsx,change-password-form.tsx}`, `apps/admin/src/components/layout/{sidebar.tsx,topbar.tsx,mobile-nav.tsx,page-header.tsx,nav-items.ts}`, `apps/admin/src/app/login/page.tsx`, `apps/admin/src/app/(panel)/{layout.tsx,account/page.tsx}`, tests।

**Interfaces:**
- Consumes: Task 7 lib, Task 8 UI।
- Produces:
  - `useAdmin(): {admin: Admin | null, loading: boolean}`; `type Admin = {user_id: string, name: string, role: string, is_super: boolean, permissions: PermissionKey[]}` (`admin_me()`)।
  - `<Can perm="users.block">…</Can>` ও `useCan(perm): boolean`; `<RequirePerm perm>` পেজ-wrapper — না থাকলে "এই পেজ দেখার অনুমতি নেই" EmptyState।
  - `NAV_ITEMS: {href, label, icon, perm?: PermissionKey}[]` — ড্যাশবোর্ড `/`, কমিটি `committees.view`, ইউজার `users.view`, Notification পাঠান `broadcast`, অ্যাপ কন্ট্রোল `app_control`, Audit log `audit.view`, টিম `admins.manage`।
  - Login flow: `signInWithPassword({email: phoneToEmail(normalizePhone(phone)), password})` → `admin_me()` null হলে `signOut()` + 'এই অ্যাকাউন্ট অ্যাডমিন নয়'; `profiles.must_change_password` true → `ChangePasswordForm` (`auth.updateUser({password})`, তারপর বিদ্যমান RPC `mark_password_changed()`); সফল হলে `?next=` বা `/`।
  - AdminGate: session নেই বা যেকোনো query-র error `isAuthError` → `signOut` + `/login?next=<current>`। React Query-র global `onError` দিয়ে।
- [ ] **Step 1: Write the failing tests** (supabase mocked): অ্যাডমিন নয় → sign out ও বার্তা; ভুল ফোন ফরম্যাট → 'সঠিক মোবাইল নম্বর দিন' এবং কোনো network call নয়; `must_change_password` → পাসওয়ার্ড বদলের ধাপ; একটা query `{hint:'USER_BLOCKED'}` ফেরালে `/login?next=%2Fusers%2F` এ যায়; `users.view` ছাড়া অ্যাডমিনের sidebar-এ 'ইউজার' নেই।
- [ ] **Step 2–4:** FAIL → implement → `npm test && npm run build` PASS।
- [ ] **Step 5: Commit** `feat(admin): login, admin gate, app shell and account page`

---

### Task 10: Dashboard

**Files:** Create `apps/admin/src/features/dashboard/{api.ts,dashboard-view.tsx,signup-chart.tsx}`, `apps/admin/src/app/(panel)/page.tsx`, test।

**Interfaces:** `fetchDashboard(): Promise<Dashboard>` (Task 2 আকার)। Chart: নিজের SVG bar (৩০টা দিন, দুই সিরিজ পাশাপাশি, hover-এ tooltip বাংলায়) — নতুন chart dependency নয়। Audit অংশ `<Can perm="audit.view">` দিয়ে `admin_list_audit(…,10,0)`।
- [ ] **Step 1: Test:** fixture দিলে চার stat-এ বাংলা অঙ্ক (`'১২'`); `audit.view` নেই → সাম্প্রতিক audit অংশ নেই; সব শূন্য → chart-এর জায়গায় 'এখনো কোনো ডাটা নেই'।
- [ ] **Step 2–4:** FAIL → implement → PASS।
- [ ] **Step 5: Commit** `feat(admin): dashboard`

---

### Task 11: কমিটি তালিকা ও বিস্তারিত

**Files:** Create `apps/admin/src/features/committees/{api.ts,committee-list.tsx,committee-detail.tsx,members-tab.tsx,rounds-tab.tsx,payments-tab.tsx,cancelled-tab.tsx,activity-tab.tsx,change-manager-dialog.tsx}`, `apps/admin/src/app/(panel)/committees/{page.tsx,view/page.tsx}`, tests।

**Interfaces:** `listCommittees(f: {q, status, mode, blocked, page})`, `getCommittee(id)`, `getPayments(id, roundId)`, `getActivity(id)`, `setCommitteeBlocked(id, blocked)` (`admin_block_committee`), `changeManager(id, userId)` (`admin_change_manager`)। Filter অবস্থা URL query-তে (`?q=&status=&page=`) যাতে back/refresh-এ থাকে। `view/page.tsx` `useSearchParams` → `Suspense`-এ মোড়া (static export শর্ত)।
- Block: confirm dialog (typed নয়) — শিরোনাম `'"<নাম>" block করবেন?'`, body: 'কমিটি সবার জন্য শুধু-দেখা হয়ে যাবে: ড্র, কিস্তি লেখা, যোগ দেওয়া বন্ধ।'; unblock: dialog নয়, toast।
- ম্যানেজার বদল: `manager_candidates` থেকে Select; খালি হলে 'অ্যাপ-ওয়ালা অনুমোদিত সদস্য নেই' এবং বোতাম বন্ধ।
- [ ] **Step 1: Test:** `committees.block` না থাকলে Block বোতাম নেই; অফলাইন সদস্যে 'অ্যাপ নেই' ব্যাজ; `?id=` না থাকলে/`NOT_FOUND` → 'কমিটি পাওয়া যায়নি' EmptyState ও তালিকায় ফেরার লিংক; daily কমিটির কিস্তি ট্যাবে `'২৫/৩০ দিন'`।
- [ ] **Step 2–4:** FAIL → implement → PASS।
- [ ] **Step 5: Commit** `feat(admin): committees list and detail`

---

### Task 12: ইউজার তালিকা ও বিস্তারিত

**Files:** Create `apps/admin/src/features/users/{api.ts,user-list.tsx,user-detail.tsx,temp-password-dialog.tsx,block-user-dialog.tsx}`, `apps/admin/src/app/(panel)/users/{page.tsx,view/page.tsx}`, tests।

**Interfaces:** `listUsers(f)`, `getUser(id)`, `setUserBlocked(id, blocked)`, `logoutEverywhere(id)`, `resetPassword(id): Promise<string>` → `supabase.functions.invoke('admin-reset-password', {body:{user_id}})`, error body-র `error` hint → `friendlyError`।
- TempPasswordDialog: ধাপ ১ confirm ('<নাম>-এর নিজের নম্বর থেকে যোগাযোগ আর কমিটি মিলিয়েছেন তো? পুরনো পাসওয়ার্ড আর কাজ করবে না, সব device থেকে বের হয়ে যাবে।', বোতাম 'অস্থায়ী পাসওয়ার্ড বানান'); ধাপ ২ পাসওয়ার্ড বড় monospace-এ, 'কপি করুন' বোতাম, নোট 'এটা আর দেখা যাবে না — এখনই ইউজারকে দিন'; বন্ধ হলে state মুছে যায়।
- BlockUserDialog: typed confirm = ইউজারের ফোন (`০১…` রূপে দেখায়, যেকোনো ফরম্যাটে টাইপ গ্রহণ — normalize করে তুলনা); `managed_active` থাকলে সতর্কবার্তা ও প্রতিটা কমিটির লিংক (`/committees/view?id=`)।
- অ্যাডমিন-ইউজারের পেজে caller super না হলে বিপদ-অঞ্চলের বোতাম বন্ধ, লেখা 'অ্যাডমিন অ্যাকাউন্টে শুধু Super Admin এটা করতে পারেন'; নিজের পেজে বিপদ-অঞ্চল নেই।
- [ ] **Step 1: Test:** পাসওয়ার্ড dialog বন্ধ করে আবার খুললে আগের পাসওয়ার্ড নেই; block dialog-এ `'+8801812990011'` টাইপ করলেও বোতাম চালু হয়; `managed_active` দুইটা → দুইটা লিংক; caller super নয় আর target অ্যাডমিন → বোতাম disabled।
- [ ] **Step 2–4:** FAIL → implement → PASS।
- [ ] **Step 5: Commit** `feat(admin): users list, detail, temp password, block and logout`

---

### Task 13: Notification পাঠান ও অ্যাপ কন্ট্রোল

**Files:** Create `apps/admin/src/features/broadcast/{api.ts,broadcast-form.tsx,committee-picker.tsx,phone-preview.tsx,broadcast-history.tsx}`, `apps/admin/src/features/app-control/{api.ts,app-control-form.tsx}`, `apps/admin/src/app/(panel)/{broadcast,app-control}/page.tsx`, tests।

**Interfaces:** `audience(target, ids)`, `pickCommittees(q)`, `sendBroadcast({title, body, target, committeeIds})`, `listBroadcasts(page)`, `getAppConfig()`, `updateAppConfig(cfg)`।
- Broadcast: শিরোনাম ≤১২০ ও বার্তা ≤১০০০ (কাউন্টার); লক্ষ্য বদলালে audience সংখ্যা আনে ('<n> জন পাবেন'); confirm dialog 'এখনই <n> জনকে পাঠাবেন?' (বোতাম 'পাঠান'); পাঠানোর পরে form খালি, ইতিহাস refetch, toast।
- App control: সেভে client-side একই version যাচাই (`BAD_VERSION`, `MIN_ABOVE_LATEST` বার্তা ঘরের নিচে); maintenance false→true হলে confirm 'সব ইউজার অ্যাপ ব্যবহার করতে পারবে না'; শুধু বদলানো ঘর থাকলে সেভ বোতাম চালু; 'শেষ বদল: <নাম>, <সময়>'। Date-time picker নিজের (Task 8 kit-এ না থাকলে এখানে `features/app-control/until-picker.tsx`)।
- [ ] **Step 1: Test:** `committees` লক্ষ্যে কোনো কমিটি না বাছলে পাঠান বোতাম বন্ধ; audience ০ → 'কেউ পাবেন না' ও বোতাম বন্ধ; min `1.10.0` latest `1.9.0` → 'সর্বনিম্ন ভার্সন সর্বশেষের চেয়ে বড়' এবং RPC ডাকা হয় না; কিছু না বদলালে সেভ disabled।
- [ ] **Step 2–4:** FAIL → implement → PASS।
- [ ] **Step 5: Commit** `feat(admin): broadcast and app control pages`

---

### Task 14: Audit log ও টিম

**Files:** Create `apps/admin/src/features/audit/{api.ts,audit-list.tsx,action-labels.ts}`, `apps/admin/src/features/team/{api.ts,admins-tab.tsx,roles-tab.tsx,add-admin-dialog.tsx,role-editor.tsx}`, `apps/admin/src/app/(panel)/{audit,team}/page.tsx`, tests।

**Interfaces:**
- `ACTION_LABELS: Record<string, string>` — `committee.block` 'কমিটি block', `committee.unblock`, `committee.set_manager` 'ম্যানেজার বদল', `user.block`, `user.unblock`, `user.logout_all`, `user.password_reset` 'অস্থায়ী পাসওয়ার্ড', `app_config.update`, `broadcast.send`, `admin.add`, `admin.update`, `admin.remove`, `role.create`, `role.update`, `role.delete`; অজানা → raw key।
- Audit: filter (অ্যাডমিন Select, কাজ Select, তারিখ পরিসর) URL-এ; সারি ক্লিকে Drawer-এ detail (`app_config.update`-এ from→to টেবিল, বাকিতে key/value); target লিংক কমিটি/ইউজার পেজে।
- টিম: `listTeam()`, `listRoles()`, `addAdmin(phone, roleId)`, `updateAdmin(userId, roleId, disabled)`, `removeAdmin(userId)` (typed confirm = ফোন), `saveRole({id?, name, description, permissions})`, `deleteRole(id)` (typed confirm = role-এর নাম)। Role editor-এ caller-এর নেই এমন permission checkbox disabled (super ছাড়া), পাশে 'আপনার নিজের এই অনুমতি নেই'। Locked role-এ সম্পাদনা নেই। নিজের সারিতে কাজের বোতাম নেই।
- [ ] **Step 1: Test:** অজানা action raw দেখায়; super নয় এমন caller-এর role editor-এ `broadcast` disabled; locked role-এর সারিতে সম্পাদনা/মোছা নেই; `ROLE_IN_USE` এলে বাংলা বার্তা dialog-এ।
- [ ] **Step 2–4:** FAIL → implement → PASS।
- [ ] **Step 5: Commit** `feat(admin): audit log and team pages`

---

### Task 15: GitHub Pages-এ deploy

**Files:** Modify `.github/workflows/pages.yml`, `README.md` (নতুন অংশ "অ্যাডমিন প্যানেল": লোকাল চালানো, env, deploy, প্রথম Super Admin)।

- workflow: trigger paths-এ `apps/admin/**`; `actions/setup-node@v4` (node 22, npm cache `apps/admin/package-lock.json`); `npm ci`, `npm run lint`, `npm test`, `npm run build` (`working-directory: apps/admin`, env `NEXT_PUBLIC_SUPABASE_URL: ${{ vars.NEXT_PUBLIC_SUPABASE_URL }}`, `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: ${{ vars.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY }}`); বিদ্যমান rsync-এর পরে `cp -R apps/admin/out _site/admin`। Build-এ env না থাকলে `lib/supabase.ts` build-time-এ স্পষ্ট error দেবে (খালি key-তে site deploy হবে না)।
- [ ] **Step 1:** লোকালে `cd apps/admin && NEXT_PUBLIC_SUPABASE_URL=… NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY=… npm run build` (মান `apps/mobile/env/dev.json` থেকে) → `out/` তৈরি; `npx serve` দিয়ে `/draw-manager/admin/login/` খোলে, asset 404 নেই।
- [ ] **Step 2:** `python3 apps/web/check.py` → আগের মতো পাস।
- [ ] **Step 3: Commit** `ci: build and deploy the admin panel under /admin`

---

### Task 16: অ্যাপে notification তালিকা

**Files:**
- Create: `apps/mobile/lib/features/notifications/{notification_models.dart,notification_repository.dart,notification_providers.dart,notifications_screen.dart}`, `apps/mobile/test/notifications_test.dart`
- Modify: `apps/mobile/lib/features/home/home_screen.dart` (header-এ ঘণ্টা), `apps/mobile/lib/router.dart` (`/notifications`), `apps/mobile/lib/features/notifications/push_service.dart` (`kind == 'broadcast'` → `/notifications`), `apps/mobile/assets/translations/{bn,en}.json` (`notifications.*`), `apps/mobile/pubspec.yaml` (`version: 1.1.0+2`)

**Interfaces:**
- `AppNotification {id, kind, committeeId?, committeeName?, data, createdAt, readAt?}`।
- `NotificationRepository.page({DateTime? before, int limit = 30}) → Future<List<AppNotification>>` (`notifications` select `*, committees(name)` order `created_at desc`), `unreadCount() → Future<int>`, `markRead(List<String> ids)` (`mark_notifications_read`), `markAllRead()` (`mark_all_notifications_read`)।
- লেখা: প্রতিটা kind-এর শিরোনাম/বার্তা অ্যাপের ভেতরে `send-push/text.ts`-এর একই বাক্য (translation key `notifications.kinds.<kind>` + তারিখ/টাকা `fmt`/`money` দিয়ে); `broadcast` → data.title/data.body।
- আচরণ: ট্যাপে পড়া হয়; committeeId থাকলে `committeeLocation(id, tab: tabForPushKind(kind))`; broadcast-এ bottom sheet-এ পুরো বার্তা; 'সব পড়া হয়েছে'; pull-to-refresh; নিচে গেলে পরের পাতা; খালি অবস্থা; ঘণ্টায় unread badge (৯৯+), screen থেকে ফিরলে refresh।
- [ ] **Step 1: Write the failing tests** — fake repository দিয়ে: unread ৩ → ঘণ্টায় '৩'; ১২০ → '৯৯+'; broadcast ট্যাপে sheet-এ পুরো body এবং `markRead([id])`; `draw_result` ট্যাপে কমিটির ড্র tab-এ যায়; খালি → খালি-অবস্থা লেখা; `tabForPushKind('broadcast')` ব্যবহার হয় না, push routing test: broadcast → `/notifications`।
- [ ] **Step 2: Run** `cd apps/mobile && flutter test test/notifications_test.dart` → FAIL।
- [ ] **Step 3: Implement**।
- [ ] **Step 4: Run** `flutter analyze && flutter test` → সব সবুজ (`no_stock_widgets_test` সহ)।
- [ ] **Step 5: Commit** `feat(mobile): notifications screen and bell, version 1.1.0`

---

### Task 17: লাইভ (প্রতিটা ধাপে মালিকের OK)

- [ ] **Step 1:** `scripts/db-migrate.sh --status` → নতুন পাঁচটা pending; মালিকের OK নিয়ে `scripts/db-migrate.sh`; তারপর `scripts/db-test.sh` সব সবুজ।
- [ ] **Step 2:** OK নিয়ে `npx supabase functions deploy admin-reset-password --use-api --yes`, `send-push` ও `manager-reset-password` redeploy (`send-push` `--no-verify-jwt`)।
- [ ] **Step 3:** `scripts/bootstrap-super-admin.sh <phone>` লেখা (Create): `.env` থেকে সংযোগ, `normalize_phone` দিয়ে profile খোঁজে, না থাকলে থামে, `admins`-এ Super Admin role দিয়ে বসায়, ইতিমধ্যে থাকলে কিছু করে না। মালিকের ফোন নম্বর জিজ্ঞেস করে, OK নিয়ে চালানো।
- [ ] **Step 4:** GitHub repository variable দুটো (`NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`) — `gh variable set`, OK নিয়ে।
- [ ] **Step 5:** release APK build (README "ডাউনলোড সাইট আপডেট"), `apps/web` version text ১.১.০, branch merge ও push — OK নিয়ে। Pages deploy শেষে লাইভ `/draw-manager/admin/` এ login, প্রতিটা পেজ খুলে দেখা; একটা broadcast নিজেকে (একটা টেস্ট কমিটি লক্ষ্য করে) পাঠিয়ে অ্যাপের তালিকায় দেখা।
- [ ] **Step 6:** memory/README আপডেট।
