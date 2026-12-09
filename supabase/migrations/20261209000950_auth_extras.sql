-- Auth extras: email_codes (Edge Function only), change_my_phone, mark_password_changed.

create table public.email_codes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  purpose text not null check (purpose in ('verify', 'reset')),
  email text,
  code_hash text not null,           -- sha256 hex of (user_id || ':' || code); never the code itself
  attempts int not null default 0,
  expires_at timestamptz not null,
  consumed_at timestamptz,
  created_at timestamptz not null default now()
);
create index email_codes_user_idx on public.email_codes (user_id, purpose, created_at desc);
alter table public.email_codes enable row level security;
-- No policies: only service_role (bypasses RLS) may touch it.
revoke all on public.email_codes from public, anon, authenticated;
grant select, insert, update, delete on public.email_codes to service_role;

create or replace function public.change_my_phone(p_new_phone text) returns void
language plpgsql security definer set search_path = '' as $$
declare u uuid := public._require_auth(); v_phone text := public.normalize_phone(p_new_phone); v_old text;
begin
  select phone into v_old from public.profiles where id = u;
  if v_old = v_phone then return; end if;
  if exists (select 1 from public.profiles where phone = v_phone and id <> u) then
    raise exception 'phone already used' using hint = 'PHONE_TAKEN';
  end if;
  update public.profiles set phone = v_phone where id = u;
  update public.committee_members set phone = v_phone where user_id = u;
end $$;

create or replace function public.mark_password_changed() returns void
language plpgsql security definer set search_path = '' as $$
declare u uuid := public._require_auth();
begin
  update public.profiles set must_change_password = false where id = u;
end $$;

revoke execute on function public.change_my_phone(text), public.mark_password_changed() from public, anon;
grant execute on function public.change_my_phone(text), public.mark_password_changed() to authenticated, service_role;
