-- Core: profiles, normalized unique phone, device tokens.
create extension if not exists pgcrypto with schema extensions;

create or replace function public.set_updated_at()
returns trigger language plpgsql set search_path = '' as $$
begin
  new.updated_at := now();
  return new;
end $$;

create or replace function public._require_auth()
returns uuid language plpgsql stable set search_path = '' as $$
declare v uuid := (select auth.uid());
begin
  if v is null then
    raise exception 'লগইন করা নেই' using hint = 'NOT_AUTH';
  end if;
  return v;
end $$;

-- Bangladeshi mobile number -> '+8801XXXXXXXXX'
create or replace function public.normalize_phone(p text)
returns text language plpgsql immutable set search_path = '' as $$
declare d text;
begin
  d := regexp_replace(translate(coalesce(p, ''), '০১২৩৪৫৬৭৮৯', '0123456789'), '[^0-9]', '', 'g');
  if d like '88%' then d := substr(d, 3); end if;
  if d !~ '^01[3-9][0-9]{8}$' then
    raise exception 'ফোন নম্বর সঠিক নয়' using hint = 'INVALID_PHONE';
  end if;
  return '+88' || d;
end $$;

create table public.profiles (
  id                   uuid primary key references auth.users(id) on delete cascade,
  full_name            text not null,
  phone                text not null unique,
  email                text,
  email_verified       boolean not null default false,
  avatar_url           text,
  is_blocked           boolean not null default false,
  must_change_password boolean not null default false,
  locale               text not null default 'bn',
  created_at           timestamptz not null default now(),
  updated_at           timestamptz not null default now()
);
create trigger profiles_updated_at before update on public.profiles
  for each row execute function public.set_updated_at();

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = '' as $$
declare v_name text; v_phone text;
begin
  v_phone := public.normalize_phone(new.raw_user_meta_data ->> 'phone');
  v_name := coalesce(nullif(trim(new.raw_user_meta_data ->> 'full_name'), ''), 'সদস্য');
  begin
    insert into public.profiles (id, full_name, phone) values (new.id, v_name, v_phone);
  exception when unique_violation then
    raise exception 'এই ফোন নম্বর আগেই নেওয়া হয়েছে' using hint = 'PHONE_TAKEN';
  end;
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

create table public.device_tokens (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references public.profiles(id) on delete cascade,
  token       text not null unique,
  platform    text not null check (platform in ('android', 'ios', 'web')),
  app_version text,
  updated_at  timestamptz not null default now()
);
create index device_tokens_user_idx on public.device_tokens(user_id);
create trigger device_tokens_updated_at before update on public.device_tokens
  for each row execute function public.set_updated_at();

create or replace function public.update_my_profile(p_full_name text, p_avatar_url text)
returns void language plpgsql security definer set search_path = '' as $$
declare v uuid := public._require_auth(); n text := trim(coalesce(p_full_name, ''));
begin
  if n = '' then
    raise exception 'নাম দিন' using hint = 'INVALID_NAME';
  end if;
  update public.profiles set full_name = n, avatar_url = p_avatar_url where id = v;
end $$;

-- ---------- RLS + grants ----------
alter table public.profiles enable row level security;
alter table public.device_tokens enable row level security;

create policy profiles_select_own on public.profiles for select to authenticated
  using (id = (select auth.uid()));
create policy device_tokens_own on public.device_tokens for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

revoke all on public.profiles, public.device_tokens from anon, authenticated;
grant select on public.profiles to authenticated;
grant select, insert, update, delete on public.profiles to service_role;
grant select, insert, update, delete on public.device_tokens to authenticated, service_role;

revoke execute on function public.update_my_profile(text, text) from public, anon;
grant execute on function public.update_my_profile(text, text) to authenticated, service_role;
