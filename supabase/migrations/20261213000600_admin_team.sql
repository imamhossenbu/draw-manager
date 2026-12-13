-- Super admin panel, task 5: team and role management RPCs (privilege-escalation safe).

-- ---------- internal helpers ----------
-- The caller's permission keys; every key for a locked (Super Admin) role, empty for non-admins.
create or replace function public._my_permissions() returns text[]
language sql stable security definer set search_path = '' as $$
  select coalesce((
    select case when r.is_locked then public.admin_permission_keys() else r.permissions end
    from public.admins a
      join public.admin_roles r on r.id = a.role_id
      join public.profiles p on p.id = a.user_id
    where a.user_id = (select auth.uid()) and a.disabled_at is null and not p.is_blocked), '{}'::text[])
$$;
revoke execute on function public._my_permissions() from public, anon, authenticated;

-- True when a non-super caller may not hand out this role: it is locked or holds a key the caller lacks.
create or replace function public._role_exceeds_caller(p_role uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select not public._is_super()
    and exists (select 1 from public.admin_roles r
                where r.id = p_role and (r.is_locked or not (r.permissions <@ public._my_permissions())))
$$;
revoke execute on function public._role_exceeds_caller(uuid) from public, anon, authenticated;

create or replace function public._escalation() returns void
language plpgsql set search_path = '' as $$
begin
  raise exception 'নিজের চেয়ে বেশি অনুমতি দেওয়া যায় না' using hint = 'PERMISSION_ESCALATION';
end $$;
revoke execute on function public._escalation() from public, anon, authenticated;

-- ---------- admin_list_team ----------
create or replace function public.admin_list_team() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public._require_permission('admins.manage');
  return coalesce((select jsonb_agg(jsonb_build_object(
      'user_id', a.user_id, 'full_name', p.full_name, 'phone', p.phone,
      'role_id', r.id, 'role_name', r.name, 'is_super', r.is_locked,
      'disabled_at', a.disabled_at, 'invited_by_name', ip.full_name, 'created_at', a.created_at)
      order by a.created_at, a.user_id)
    from public.admins a
      join public.profiles p on p.id = a.user_id
      join public.admin_roles r on r.id = a.role_id
      left join public.profiles ip on ip.id = a.invited_by), '[]'::jsonb);
end $$;
revoke execute on function public.admin_list_team() from public, anon;
grant execute on function public.admin_list_team() to authenticated, service_role;

-- ---------- admin_list_roles ----------
create or replace function public.admin_list_roles() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public._require_permission('admins.manage');
  return coalesce((select jsonb_agg(jsonb_build_object(
      'id', r.id, 'name', r.name, 'description', r.description, 'is_locked', r.is_locked,
      'permissions', to_jsonb(r.permissions),
      'admin_count', (select count(*) from public.admins a where a.role_id = r.id))
      order by r.is_locked desc, r.created_at, r.id)
    from public.admin_roles r), '[]'::jsonb);
end $$;
revoke execute on function public.admin_list_roles() from public, anon;
grant execute on function public.admin_list_roles() to authenticated, service_role;

-- ---------- admin_add_admin ----------
create or replace function public.admin_add_admin(p_phone text, p_role uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
declare v_phone text; v_user uuid; v_blocked boolean;
begin
  perform public._require_permission('admins.manage');
  v_phone := public._search_phone(p_phone);
  if v_phone is not null then
    select id, is_blocked into v_user, v_blocked from public.profiles where phone = v_phone;
  end if;
  if v_user is null then
    raise exception 'এই নম্বরে অ্যাপের কোনো ইউজার নেই' using hint = 'NOT_APP_USER';
  end if;
  if exists (select 1 from public.admins where user_id = v_user) then
    raise exception 'ইনি আগে থেকেই অ্যাডমিন' using hint = 'ALREADY_ADMIN';
  end if;
  if not exists (select 1 from public.admin_roles where id = p_role) then
    raise exception 'ভূমিকা পাওয়া যায়নি' using hint = 'NOT_FOUND';
  end if;
  if public._role_exceeds_caller(p_role) then
    perform public._escalation();
  end if;
  if v_blocked then
    raise exception 'এই ইউজারের অ্যাকাউন্ট বন্ধ করা হয়েছে' using hint = 'TARGET_BLOCKED';
  end if;
  insert into public.admins (user_id, role_id, invited_by) values (v_user, p_role, (select auth.uid()));
  perform public._audit('admin.add', 'user', v_user::text, jsonb_build_object('role', p_role));
  return v_user;
end $$;
revoke execute on function public.admin_add_admin(text, uuid) from public, anon;
grant execute on function public.admin_add_admin(text, uuid) to authenticated, service_role;

-- ---------- admin_update_admin ----------
-- p_role / p_disabled null = leave unchanged.
create or replace function public.admin_update_admin(p_user uuid, p_role uuid, p_disabled boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare v_old_role uuid; v_old_disabled timestamptz; v_new_role uuid; v_new_disabled timestamptz;
begin
  perform public._require_permission('admins.manage');
  if p_user = (select auth.uid()) then
    raise exception 'নিজের উপর এটা করা যায় না' using hint = 'SELF_TARGET';
  end if;
  select role_id, disabled_at into v_old_role, v_old_disabled from public.admins where user_id = p_user;
  if not found then
    raise exception 'অ্যাডমিন পাওয়া যায়নি' using hint = 'NOT_FOUND';
  end if;
  if p_role is not null and not exists (select 1 from public.admin_roles where id = p_role) then
    raise exception 'ভূমিকা পাওয়া যায়নি' using hint = 'NOT_FOUND';
  end if;
  if public._role_exceeds_caller(v_old_role) or (p_role is not null and public._role_exceeds_caller(p_role)) then
    perform public._escalation();
  end if;
  v_new_role := coalesce(p_role, v_old_role);
  v_new_disabled := case when p_disabled is null then v_old_disabled
                         when p_disabled then coalesce(v_old_disabled, now()) else null end;
  set constraints public.admins_keep_super_admin immediate;
  update public.admins set role_id = v_new_role, disabled_at = v_new_disabled where user_id = p_user;
  set constraints public.admins_keep_super_admin deferred;
  perform public._audit('admin.update', 'user', p_user::text, jsonb_build_object(
    'role', jsonb_build_object('from', v_old_role, 'to', v_new_role),
    'disabled', jsonb_build_object('from', v_old_disabled is not null, 'to', v_new_disabled is not null)));
end $$;
revoke execute on function public.admin_update_admin(uuid, uuid, boolean) from public, anon;
grant execute on function public.admin_update_admin(uuid, uuid, boolean) to authenticated, service_role;

-- ---------- admin_remove_admin ----------
create or replace function public.admin_remove_admin(p_user uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare v_role uuid;
begin
  perform public._require_permission('admins.manage');
  if p_user = (select auth.uid()) then
    raise exception 'নিজের উপর এটা করা যায় না' using hint = 'SELF_TARGET';
  end if;
  select role_id into v_role from public.admins where user_id = p_user;
  if not found then
    raise exception 'অ্যাডমিন পাওয়া যায়নি' using hint = 'NOT_FOUND';
  end if;
  if public._role_exceeds_caller(v_role) then
    perform public._escalation();
  end if;
  set constraints public.admins_keep_super_admin immediate;
  delete from public.admins where user_id = p_user;
  set constraints public.admins_keep_super_admin deferred;
  perform public._audit('admin.remove', 'user', p_user::text, jsonb_build_object('role', v_role));
end $$;
revoke execute on function public.admin_remove_admin(uuid) from public, anon;
grant execute on function public.admin_remove_admin(uuid) to authenticated, service_role;

-- ---------- admin_save_role ----------
create or replace function public.admin_save_role(p_id uuid, p_name text, p_description text, p_permissions text[])
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_perms text[] := coalesce(p_permissions, '{}'); v_id uuid; v_old public.admin_roles;
begin
  perform public._require_permission('admins.manage');
  if p_id is not null then
    select * into v_old from public.admin_roles where id = p_id;
    if not found then
      raise exception 'ভূমিকা পাওয়া যায়নি' using hint = 'NOT_FOUND';
    end if;
    if v_old.is_locked then
      raise exception 'Super Admin ভূমিকা বদলানো বা মোছা যায় না' using hint = 'ROLE_LOCKED';
    end if;
  end if;
  if not public._is_super() then
    if not (v_perms <@ public._my_permissions())
       or (p_id is not null and public._role_exceeds_caller(p_id))
       or (p_id is not null and exists (select 1 from public.admins
             where user_id = (select auth.uid()) and role_id = p_id)) then
      perform public._escalation();
    end if;
  end if;
  if p_id is null then
    insert into public.admin_roles (name, description, permissions)
    values (trim(coalesce(p_name, '')), nullif(trim(coalesce(p_description, '')), ''), v_perms)
    returning id into v_id;
    perform public._audit('role.create', 'role', v_id::text,
      jsonb_build_object('name', trim(p_name), 'permissions', to_jsonb(v_perms)));
  else
    update public.admin_roles
       set name = trim(coalesce(p_name, '')), description = nullif(trim(coalesce(p_description, '')), ''),
           permissions = v_perms
     where id = p_id;
    v_id := p_id;
    perform public._audit('role.update', 'role', v_id::text, jsonb_build_object(
      'name', jsonb_build_object('from', v_old.name, 'to', trim(p_name)),
      'permissions', jsonb_build_object('from', to_jsonb(v_old.permissions), 'to', to_jsonb(v_perms))));
  end if;
  return v_id;
end $$;
revoke execute on function public.admin_save_role(uuid, text, text, text[]) from public, anon;
grant execute on function public.admin_save_role(uuid, text, text, text[]) to authenticated, service_role;

-- ---------- admin_delete_role ----------
create or replace function public.admin_delete_role(p_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare v_role public.admin_roles;
begin
  perform public._require_permission('admins.manage');
  select * into v_role from public.admin_roles where id = p_id;
  if not found then
    raise exception 'ভূমিকা পাওয়া যায়নি' using hint = 'NOT_FOUND';
  end if;
  if v_role.is_locked then
    raise exception 'Super Admin ভূমিকা বদলানো বা মোছা যায় না' using hint = 'ROLE_LOCKED';
  end if;
  if public._role_exceeds_caller(p_id) then
    perform public._escalation();
  end if;
  if exists (select 1 from public.admins where role_id = p_id) then
    raise exception 'এই ভূমিকায় অ্যাডমিন আছেন, আগে তাঁদের ভূমিকা বদলান' using hint = 'ROLE_IN_USE';
  end if;
  delete from public.admin_roles where id = p_id;
  perform public._audit('role.delete', 'role', p_id::text, jsonb_build_object('name', v_role.name));
end $$;
revoke execute on function public.admin_delete_role(uuid) from public, anon;
grant execute on function public.admin_delete_role(uuid) to authenticated, service_role;
