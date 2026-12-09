# Supabase notes

## Auth Edge Functions (deploy and verify — owner steps)

Functions: `signup` (no JWT), `manager-reset-password` (JWT required), `change-phone` (JWT required), `email-code` (JWT checked inside per action), `send-push` (no JWT, shared secret).

**Signup goes through the `signup` function, not `auth.signUp`.** Supabase Auth rejects the synthetic login email
`<8801XXXXXXXXX>@phone.drawmanager.app` on public signup (the domain has no mail records), so `signup` creates the
account with the admin API, already confirmed. Body `{full_name, phone, password}` -> `200 {ok, phone}`;
errors `400 INVALID_PHONE | WEAK_PASSWORD | INVALID_NAME`, `409 PHONE_TAKEN`, `429 TOO_MANY_REQUESTS`
(5 per IP per hour, 200 per hour overall, migration 1200). The app then calls `signInWithPassword`.
Migrations 0950, 0951 and 0960 (and 1100) must be applied first (`bash scripts/db-migrate.sh`).

### Deploy

```bash
supabase functions deploy manager-reset-password
supabase functions deploy change-phone
supabase functions deploy email-code --no-verify-jwt
supabase functions deploy signup --no-verify-jwt
# mail: Gmail SMTP (app password) — or RESEND_API_KEY instead of the SMTP_* secrets
supabase secrets set SMTP_HOST=smtp.gmail.com SMTP_PORT=465 SMTP_USER=<gmail> SMTP_PASS=<app password> EMAIL_FROM="ড্র ম্যানেজার <gmail>"
```
Add `--use-api` to deploy without Docker. Code emails use the branded Bangla template in `functions/email-code/template.ts`.

`SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY` are injected automatically.
Without mail secrets (SMTP or Resend): `send_verify` returns 503 `EMAIL_NOT_CONFIGURED`, `send_reset` still returns `{ok:true}` (nothing is sent).

### Manual checks (curl)

Set `URL=https://<ref>.supabase.co`, `ANON=<anon key>`; `MGR` = a manager's access token.

1. Allowed reset (member only in the manager's committee, no verified email):
   ```bash
   curl -s -X POST $URL/functions/v1/manager-reset-password -H "apikey: $ANON" \
     -H "Authorization: Bearer $MGR" -H 'Content-Type: application/json' \
     -d '{"committee_id":"<committee>","user_id":"<member>"}'
   ```
   Expect `200 {"temp_password":"XXXXXXXX"}` (8 chars). Then sign in with `<member phone as 8801XXXXXXXXX>@phone.drawmanager.app` and that password: works; `profiles.must_change_password = true`; an `activity_log` row (`table_name='auth'`, `action='reset_password'`) exists. The app then calls `mark_password_changed()` after the forced change.
2. User who is also in another manager's committee (or has a verified email, or is the caller): expect `403 {"error":"RESET_NOT_ALLOWED"}`. No token: `401`.
3. Unknown phone:
   ```bash
   curl -s -X POST $URL/functions/v1/email-code -H "apikey: $ANON" -H 'Content-Type: application/json' \
     -d '{"action":"send_reset","phone":"01700000000"}'
   ```
   Expect `200 {"ok":true}` (same reply for a phone with no verified email).
4. `confirm_reset` with a wrong code or unknown phone: `400 {"error":"INVALID_CODE"}`. Password under 6 chars: `400 WEAK_PASSWORD`.
5. With a user token: `{"action":"send_verify","email":"you@example.com","current_password":"<their password>"}` (wrong password: `401 WRONG_PASSWORD`) -> `200 {"ok":true}` and a mail arrives; `{"action":"confirm_verify","code":"123456"}` -> `profiles.email_verified = true`. A second send within 60 s: `429 TOO_MANY_REQUESTS`.
6. Full reset: verified user, `send_reset` -> code mail -> `confirm_reset {phone, code, new_password}` -> `200 {"ok":true}`; old sessions are revoked (existing access tokens live until expiry, max 1 h), new password works.

7. Change phone (user token `$TOK`):
   ```bash
   curl -s -X POST $URL/functions/v1/change-phone -H "apikey: $ANON" -H "Authorization: Bearer $TOK" \
     -H 'Content-Type: application/json' -d '{"current_password":"<password>","new_phone":"01711111111"}'
   ```
   Expect `200 {"phone":"+8801711111111"}`; login now works with `8801711111111@phone.drawmanager.app`. Wrong password: `401 WRONG_PASSWORD`; a number used by another account: `409 PHONE_TAKEN`; bad number: `400 INVALID_PHONE`.

`send_reset` always replies `{ok:true}` at once (work runs in the background); `confirm_reset` takes at least 400 ms on every path. A user is also capped at 10 wrong codes per 24 h.

Codes: 6 digits, stored as sha256(user_id:code), valid 10 min, voided after 5 wrong tries; at most 5 sends/hour and 60 s apart per user.

## Migrations (`supabase/migrations`, apply with `bash scripts/db-migrate.sh`; tests: `bash scripts/db-test.sh`)

| File | Purpose |
|---|---|
| 0100_core | profiles, phone normalisation (`+8801XXXXXXXXX`), device tokens, signup trigger |
| 0200_committees | committees, committee_members, shares, join code, join/approve flow, offline members |
| 0300_rounds | rounds generated when a committee starts, round dates |
| 0400_payments | payments, payment_log, record/update/delete payment rules |
| 0500_draw | draw_preview / draw_round / cancel_draw / mark_payout |
| 0510_draw_fixes | committee lock mode (FOR NO KEY UPDATE, avoids a deadlock with payment inserts) and `POOL_SHRUNK` on redraw after cancel |
| 0600_admin_ops | share transfer, service_role-only `admin_set_manager` / `set_committee_blocked`, manager password-reset rule |
| 0700_notifications | notifications, push trigger (Vault `push_url`/`push_secret`), daily reminders cron |
| 0710_notify_guards | notification triggers can never break the main write |
| 0800_activity | activity_log audit triggers |
| 0900_rls_grants | `payments_public` / `member_profiles` views, write lockdown, realtime |
| 0910_rls_fixes | RLS and default-privilege fixes |
| 0950_auth_extras | email_codes, `mark_password_changed` (its `change_my_phone` was dropped in 0960) |
| 0951_revoke_sessions | `_revoke_user_sessions` |
| 0960_auth_fixes | `_change_phone` (replaces `change_my_phone`), email-code helpers `_email_code_issue` / `_email_code_check` |
| 1000_admin_panel | admin_roles, admins, app_config, broadcasts, admin_audit_log, deletion_requests, admin ops RPCs, account purge + cron |
| 1010_admin_fixes | audit log allows only the FK set-null, admin tables made read-only, purge fixes (last Super Admin, setup/pending memberships), anon column-level app_config |
| 1020_purge_transfers | purge also clears share_transfers that reference the setup/pending memberships it deletes |
| 1100_final_fixes | reset rule excludes admins and blocked committees, chunked push (500 ids), no-op payment updates not logged, `remove_member`, offline-link `join_approved` notification, finished committees not joinable, `unpaid_rule` frozen after start, `draw_cancelled` carries the winner label, default function privileges revoked |
| 1200_signup_throttle | `signup_attempts` + `_signup_allowed(ip)` (service_role only): 5 signups per IP per hour, 200 per hour overall |

## RPCs and who may call them

Every RPC is `security definer`, raises errors with `hint = '<CODE>'` and a Bangla message. The app never writes tables directly; it reads (RLS filtered) and calls RPCs.

| Caller | RPCs |
|---|---|
| any signed-in user | `create_committee`, `request_join`, `preview_join_code`, `update_my_profile`, `register_device_token`, `mark_notifications_read`, `mark_password_changed`, `request_account_deletion`, `cancel_account_deletion`, `committee_member_contacts` (manager of that committee only), `round_payment_status`, `draw_preview` (members) |
| committee manager | `start_committee`, `update_committee`, `delete_committee`, `set_archived`, `regenerate_join_code`, `pending_join_requests`, `respond_join_request`, `add_offline_member`, `add_shares`, `remove_share`, `remove_member`, `rename_share`, `transfer_share`, `set_round_date`, `record_payment`, `record_payments_bulk`, `update_payment`, `delete_payment`, `draw_round`, `cancel_draw`, `mark_payout`, `can_manager_reset_password` |
| admin (`has_permission`) | `admin_me` (any admin), `admin_block_committee` (`committees.block`), `admin_change_manager` (`committees.set_manager`); direct table access under RLS is limited to: `broadcasts` (`broadcast`), `admin_audit_log` select (`audit.view`), and select-only on `admin_roles` / `admins` / `app_config`. Writes to `app_config`, `admins` and `admin_roles` have no policy or grant yet; validated admin RPCs for them come in Plan 3 (until then use the SQL editor / service_role) |
| service_role only | `admin_set_manager`, `set_committee_blocked`, `purge_due_accounts` (cron), `_change_phone`, `_email_code_issue`, `_email_code_check`, `_revoke_user_sessions`, `_send_reminders` |

Permission keys: `committees.view, users.view, users.reset_password, committees.block, committees.set_manager, broadcast, app_control, audit.view, admins.manage`. The locked `Super Admin` role (seeded) holds all nine and cannot be edited, deleted or left empty.

Account deletion: `request_account_deletion()` returns the purge date (30 days). It raises `SOLE_MANAGER` while the user manages a committee in `setup` or `running`. After the grace period the daily cron `purge-deleted-accounts` (20:30 UTC = 02:30 Dhaka) deletes the auth user and profile; their `committee_members` rows stay with `display_name = 'সাবেক সদস্য'`, `user_id = null`, `phone = null`; finished committees keep `manager_id = null`; rounds, payments and shares are untouched (`payments.recorded_by` becomes null; this does not write to `payment_log`). Pending requests and memberships in setup committees are deleted instead of anonymized. Users who manage a setup/running committee at purge time, and the last active Super Admin, are skipped. Signing in again lets the app call `cancel_account_deletion()`.

## Hint codes

| Code | Meaning |
|---|---|
| NOT_AUTH | not signed in |
| NOT_ADMIN | caller is not an active admin |
| NO_PERMISSION | admin lacks the needed permission |
| NOT_FOUND | committee/record not found |
| INVALID_PHONE, PHONE_TAKEN | phone format / already used |
| INVALID_CODE, INVALID_NAME, INVALID_AMOUNT, INVALID_CADENCE, INVALID_COUNT, INVALID_DATE, INVALID_METHOD, INVALID_TOKEN, INVALID_PLATFORM | input validation |
| ALREADY_MEMBER, NOT_MEMBER, NOT_MANAGER, SAME_MEMBER | membership / role checks |
| SOLE_MANAGER | account deletion while managing a setup/running committee; `remove_member` on the manager |
| MEMBER_HAS_SHARES | `remove_member` in a running/finished committee while the member owns shares |
| COMMITTEE_BLOCKED, COMMITTEE_NOT_SETUP, COMMITTEE_NOT_RUNNING, COMMITTEE_RUNNING | committee state |
| NOT_ENOUGH_SHARES, POOL_SHRUNK | share pool |
| ALREADY_PAID | duplicate payment |
| ROUND_DRAWN, ROUND_NOT_NEXT, NOT_DRAWN, TOO_EARLY, NO_ELIGIBLE | draw / round rules |
| ALREADY_CANCELLED, NOT_LATEST_DRAW, CANCEL_WINDOW_PASSED, REASON_REQUIRED | draw cancellation |
| ROLE_LOCKED, LAST_SUPER_ADMIN | Super Admin protection |

Edge Function JSON errors: `UNAUTHENTICATED`, `BAD_REQUEST`, `METHOD_NOT_ALLOWED`, `UNKNOWN_ACTION`, `RESET_NOT_ALLOWED`, `WRONG_PASSWORD`, `WEAK_PASSWORD`, `TOO_MANY_REQUESTS`, `INVALID_CODE`, `INVALID_EMAIL`, `INVALID_PHONE`, `PHONE_TAKEN`, `EMAIL_NOT_CONFIGURED`, and failure codes `SEND_FAILED`, `CHECK_FAILED`, `RESET_FAILED`, `UPDATE_FAILED`, `CHANGE_FAILED`, `AUDIT_FAILED`, `SERVER_ERROR`.

## Dashboard setup (owner steps)

1. "Confirm email": no longer matters — accounts are created confirmed by the `signup` function.
2. Authentication, SMTP: not needed. Verification and reset codes are sent by the `email-code` function (Gmail SMTP or Resend, see secrets above), not by Supabase Auth mail, so Supabase's own email templates are never used.
3. First Super Admin (SQL editor), after that user has signed up in the app:
   ```sql
   insert into public.admins (user_id, role_id)
   select p.id, r.id from public.profiles p, public.admin_roles r
   where p.phone = '+8801XXXXXXXXX' and r.name = 'Super Admin';
   ```
4. Push: deploy `send-push` with JWT verification off (the shared secret is the guard), then set the Vault secrets and the function secret (same value):
   ```bash
   supabase functions deploy send-push --no-verify-jwt
   ```
   ```sql
   select vault.create_secret('https://<ref>.supabase.co/functions/v1/send-push', 'push_url');
   select vault.create_secret('<random long string>', 'push_secret');
   ```
   ```bash
   supabase secrets set PUSH_SECRET=<same random string> FIREBASE_SERVICE_ACCOUNT_B64=<base64 of service account json>
   ```
   Without the Vault secrets, `_push` is a no-op (notifications still saved).
5. Cron jobs (pg_cron, created by migrations, check `select jobname, schedule from cron.job`): `draw-reminders` (03:00 UTC daily) and `purge-deleted-accounts` (20:30 UTC daily).

## Notes for app builders

- Select `committee_members` with explicit columns (`id, committee_id, user_id, display_name, role, status, ...`); `phone` is not granted, so `select *` fails. A manager reads member phones through `committee_member_contacts(p_committee_id)`.
- Members read payments via the `payments_public` view (no txn id / note); managers read the `payments` table.
- Profile names/avatars of fellow members come from the `member_profiles` view.
- A member row with `user_id = null` and `display_name = 'সাবেক সদস্য'` is a deleted account; offline members also have `user_id = null` but a real name.
- Signup metadata keys read by the profile trigger: `phone` and `full_name` (pass them in `raw_user_meta_data` / `options.data`).
- `remove_member(p_member_id)`: in a setup committee the member row (and shares) is deleted; in a running/finished committee it needs a member with no shares and sets `status = 'removed'` (the member loses read access).
- Before login, read `app_config` (anon allowed, explicit columns only; `select *` and `updated_by` are denied) for min/latest version, maintenance and support contact.
