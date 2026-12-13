-- Super admin panel, task 1: user block enforced on the server, users.block permission, target guards.

-- ---------- users.block permission (10 keys) ----------
create or replace function public.admin_permission_keys() returns text[]
language sql immutable set search_path = '' as $$
  select array['committees.view','users.view','users.reset_password','committees.block',
               'committees.set_manager','broadcast','app_control','audit.view','admins.manage',
               'users.block']
$$;

alter table public.admin_roles disable trigger admin_roles_protect;
update public.admin_roles set permissions = public.admin_permission_keys() where is_locked;
alter table public.admin_roles enable trigger admin_roles_protect;

-- ---------- block enforced: every RPC starts with _require_auth ----------
create or replace function public._require_auth()
returns uuid language plpgsql stable security definer set search_path = '' as $$
declare v uuid := (select auth.uid());
begin
  if v is null then
    raise exception 'লগইন করা নেই' using hint = 'NOT_AUTH';
  end if;
  if exists (select 1 from public.profiles where id = v and is_blocked) then
    raise exception 'আপনার অ্যাকাউন্ট বন্ধ করা হয়েছে' using hint = 'USER_BLOCKED';
  end if;
  return v;
end $$;

create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.admins a join public.profiles p on p.id = a.user_id
                 where a.user_id = (select auth.uid()) and a.disabled_at is null and not p.is_blocked)
$$;

create or replace function public.has_permission(p_key text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.admins a
      join public.admin_roles r on r.id = a.role_id
      join public.profiles p on p.id = a.user_id
    where a.user_id = (select auth.uid()) and a.disabled_at is null and not p.is_blocked
      and (r.is_locked or p_key = any (r.permissions)))
$$;

-- ---------- internal helpers ----------
create or replace function public._is_super() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.admins a
      join public.admin_roles r on r.id = a.role_id
      join public.profiles p on p.id = a.user_id
    where a.user_id = (select auth.uid()) and a.disabled_at is null and not p.is_blocked and r.is_locked)
$$;
revoke execute on function public._is_super() from public, anon, authenticated;

create or replace function public._guard_user_target(p_user uuid) returns void
language plpgsql stable security definer set search_path = '' as $$
begin
  if p_user = (select auth.uid()) then
    raise exception 'নিজের উপর এটা করা যায় না' using hint = 'SELF_TARGET';
  end if;
  if not exists (select 1 from public.profiles where id = p_user) then
    raise exception 'ইউজার পাওয়া যায়নি' using hint = 'NOT_FOUND';
  end if;
  if exists (select 1 from public.admins where user_id = p_user) and not public._is_super() then
    raise exception 'অ্যাডমিনের উপর এটা করতে শুধু Super Admin পারেন' using hint = 'ADMIN_TARGET';
  end if;
end $$;
revoke execute on function public._guard_user_target(uuid) from public, anon, authenticated;

create or replace function public._set_user_blocked(p_user uuid, p_blocked boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  update public.profiles set is_blocked = p_blocked where id = p_user;
  update auth.users set banned_until = case when p_blocked then now() + interval '100 years' else null end
    where id = p_user;
  if p_blocked then
    perform public._revoke_user_sessions(p_user);
  end if;
end $$;
revoke execute on function public._set_user_blocked(uuid, boolean) from public, anon, authenticated;
