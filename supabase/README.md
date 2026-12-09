# Supabase notes

## Auth Edge Functions (deploy and verify — owner steps)

Functions: `manager-reset-password` (JWT required), `email-code` (JWT checked inside per action).
Migrations 0950 and 0951 must be applied first (`bash scripts/db-migrate.sh`).

### Deploy

```bash
supabase functions deploy manager-reset-password
supabase functions deploy email-code --no-verify-jwt
supabase secrets set RESEND_API_KEY=<resend key> EMAIL_FROM="Draw Manager <no-reply@your-domain>"
```

`SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY` are injected automatically.
Auth setting "Confirm email" must be OFF. Without the Resend secrets: `send_verify` returns 503 `EMAIL_NOT_CONFIGURED`, `send_reset` still returns `{ok:true}` (nothing is sent).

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
5. With a user token: `{"action":"send_verify","email":"you@example.com"}` -> `200 {"ok":true}` and a mail arrives; `{"action":"confirm_verify","code":"123456"}` -> `profiles.email_verified = true`. A second send within 60 s: `429 TOO_MANY_REQUESTS`.
6. Full reset: verified user, `send_reset` -> code mail -> `confirm_reset {phone, code, new_password}` -> `200 {"ok":true}`; old sessions are revoked (existing access tokens live until expiry, max 1 h), new password works.

Codes: 6 digits, stored as sha256(user_id:code), valid 10 min, voided after 5 wrong tries; at most 5 sends/hour and 60 s apart per user.
