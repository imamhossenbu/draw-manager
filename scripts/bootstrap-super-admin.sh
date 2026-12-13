#!/usr/bin/env bash
# Makes an existing app user the first Super Admin of the admin panel.
# The user must already have an account in the app (sign up there first).
# Safe to re-run: an existing active admin row is left as it is.
# Usage: scripts/bootstrap-super-admin.sh 01XXXXXXXXX
set -euo pipefail
if [[ $# -ne 1 ]]; then echo "usage: $0 <phone>" >&2; exit 2; fi
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
set -a; source "$ROOT/.env"; set +a
: "${SUPABASE_PROJECT_REF:?}" "${SUPABASE_DB_PASSWORD:?}"
export PGPASSWORD="$SUPABASE_DB_PASSWORD"
POOLER_HOST="${SUPABASE_POOLER_HOST:-aws-1-ap-south-1.pooler.supabase.com}"
CONN="host=$POOLER_HOST port=5432 dbname=postgres user=postgres.$SUPABASE_PROJECT_REF sslmode=require"

psql "$CONN" -X -q -v ON_ERROR_STOP=1 -v phone="$1" <<'SQL'
\set QUIET on
begin;
select set_config('bootstrap.phone', :'phone', true) \gset
do $$
declare
  v_phone text := public.normalize_phone(current_setting('bootstrap.phone'));
  v_user uuid; v_name text; v_role uuid; v_admin record;
begin
  select id, full_name into v_user, v_name from public.profiles where phone = v_phone;
  if v_user is null then
    raise exception 'no app account with phone % — sign up in the app first', v_phone;
  end if;
  select id into v_role from public.admin_roles where is_locked;
  select * into v_admin from public.admins where user_id = v_user;
  if found and v_admin.disabled_at is null and v_admin.role_id = v_role then
    raise notice 'already Super Admin: % (%)', v_name, v_phone;
  elsif found then
    update public.admins set role_id = v_role, disabled_at = null where user_id = v_user;
    raise notice 'updated to active Super Admin: % (%)', v_name, v_phone;
  else
    insert into public.admins (user_id, role_id) values (v_user, v_role);
    raise notice 'added Super Admin: % (%)', v_name, v_phone;
  end if;
end $$;
commit;
SQL
