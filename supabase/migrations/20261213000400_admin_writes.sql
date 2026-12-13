-- Super admin panel, task 3: user block/logout, password-reset helpers, app config, audit list.

-- ---------- admin_set_user_blocked ----------
create or replace function public.admin_set_user_blocked(p_user uuid, p_blocked boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public._require_permission('users.block');
  perform public._guard_user_target(p_user);
  perform public._set_user_blocked(p_user, coalesce(p_blocked, false));
  perform public._audit(case when coalesce(p_blocked, false) then 'user.block' else 'user.unblock' end,
    'user', p_user::text, '{}'::jsonb);
end $$;
revoke execute on function public.admin_set_user_blocked(uuid, boolean) from public, anon;
grant execute on function public.admin_set_user_blocked(uuid, boolean) to authenticated, service_role;

-- ---------- admin_logout_everywhere ----------
create or replace function public.admin_logout_everywhere(p_user uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public._require_permission('users.reset_password');
  perform public._guard_user_target(p_user);
  perform public._revoke_user_sessions(p_user);
  perform public._audit('user.logout_all', 'user', p_user::text, '{}'::jsonb);
end $$;
revoke execute on function public.admin_logout_everywhere(uuid) from public, anon;
grant execute on function public.admin_logout_everywhere(uuid) to authenticated, service_role;

-- ---------- password reset helpers (the Edge Function sets the password itself) ----------
create or replace function public.admin_check_password_reset(p_user uuid) returns void
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public._require_permission('users.reset_password');
  perform public._guard_user_target(p_user);
end $$;
revoke execute on function public.admin_check_password_reset(uuid) from public, anon;
grant execute on function public.admin_check_password_reset(uuid) to authenticated, service_role;

create or replace function public.admin_finish_password_reset(p_user uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public._require_permission('users.reset_password');
  perform public._guard_user_target(p_user);
  update public.profiles set must_change_password = true where id = p_user;
  perform public._revoke_user_sessions(p_user);
  perform public._audit('user.password_reset', 'user', p_user::text, '{}'::jsonb);
end $$;
revoke execute on function public.admin_finish_password_reset(uuid) from public, anon;
grant execute on function public.admin_finish_password_reset(uuid) to authenticated, service_role;

-- ---------- app config ----------
create or replace function public.admin_app_config() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v jsonb;
begin
  perform public._require_permission('app_control');
  select to_jsonb(c) || jsonb_build_object('updated_by_name', p.full_name)
    into v
    from public.app_config c left join public.profiles p on p.id = c.updated_by
    where c.id = 1;
  return v;
end $$;
revoke execute on function public.admin_app_config() from public, anon;
grant execute on function public.admin_app_config() to authenticated, service_role;

create or replace function public.admin_update_app_config(p_latest_version text, p_min_version text,
  p_soft_update boolean, p_maintenance boolean, p_maintenance_message text, p_maintenance_until timestamptz,
  p_support_whatsapp text, p_support_email text, p_privacy_url text, p_terms_url text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  o public.app_config;
  v_detail jsonb := '{}'::jsonb;
begin
  perform public._require_permission('app_control');
  if p_latest_version is null or p_latest_version !~ '^\d+\.\d+\.\d+$'
     or p_min_version is null or p_min_version !~ '^\d+\.\d+\.\d+$' then
    raise exception 'ভার্সন ১.২.৩ ধাঁচে দিন' using hint = 'BAD_VERSION';
  end if;
  if string_to_array(p_min_version, '.')::int[] > string_to_array(p_latest_version, '.')::int[] then
    raise exception 'সর্বনিম্ন ভার্সন সর্বশেষ ভার্সনের চেয়ে বেশি হতে পারে না' using hint = 'MIN_ABOVE_LATEST';
  end if;
  select * into o from public.app_config where id = 1 for update;

  update public.app_config set
    latest_version = p_latest_version, min_version = p_min_version,
    soft_update = coalesce(p_soft_update, soft_update),
    maintenance = coalesce(p_maintenance, maintenance),
    maintenance_message = p_maintenance_message, maintenance_until = p_maintenance_until,
    support_whatsapp = p_support_whatsapp, support_email = p_support_email,
    privacy_url = p_privacy_url, terms_url = p_terms_url,
    updated_by = (select auth.uid())
  where id = 1;

  -- audit detail: only the columns whose value actually changed
  select coalesce(jsonb_object_agg(k, jsonb_build_object('from', ov, 'to', nv)), '{}'::jsonb)
    into v_detail
    from (
      select e.key as k, e.value as ov, n.value as nv
      from jsonb_each(to_jsonb(o)) e
      join jsonb_each(to_jsonb((select c from public.app_config c where c.id = 1))) n on n.key = e.key
      where e.key not in ('updated_at', 'updated_by', 'id', 'feature_flags')
        and e.value is distinct from n.value
    ) d;
  perform public._audit('app_config.update', 'app_config', '1', v_detail);
end $$;
revoke execute on function public.admin_update_app_config(text, text, boolean, boolean, text, timestamptz, text, text, text, text) from public, anon;
grant execute on function public.admin_update_app_config(text, text, boolean, boolean, text, timestamptz, text, text, text, text) to authenticated, service_role;

-- ---------- audit list ----------
create or replace function public.admin_list_audit(p_admin uuid default null, p_action text default null,
  p_from date default null, p_to date default null, p_limit int default 25, p_offset int default 0)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_limit int := least(greatest(coalesce(p_limit, 25), 1), 100);
  v_offset int := greatest(coalesce(p_offset, 0), 0);
  v_res jsonb;
begin
  perform public._require_permission('audit.view');
  with f as (
    select l.id, l.admin_id, p.full_name as admin_name, l.action, l.target_type, l.target_id,
           case l.target_type
             when 'committee' then (select c.name from public.committees c where c.id::text = l.target_id)
             when 'user' then (select u.full_name from public.profiles u where u.id::text = l.target_id)
             when 'role' then (select r.name from public.admin_roles r where r.id::text = l.target_id)
           end as target_label,
           l.detail, l.created_at
    from public.admin_audit_log l
    left join public.profiles p on p.id = l.admin_id
    where (p_admin is null or l.admin_id = p_admin)
      and (nullif(p_action, '') is null or l.action = p_action)
      and (p_from is null or (l.created_at at time zone 'Asia/Dhaka')::date >= p_from)
      and (p_to is null or (l.created_at at time zone 'Asia/Dhaka')::date <= p_to)
  )
  select jsonb_build_object(
    'rows', coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at desc, x.id desc) from (
        select * from f order by created_at desc, id desc limit v_limit offset v_offset) x), '[]'::jsonb),
    'total', (select count(*) from f))
  into v_res;
  return v_res;
end $$;
revoke execute on function public.admin_list_audit(uuid, text, date, date, int, int) from public, anon;
grant execute on function public.admin_list_audit(uuid, text, date, date, int, int) to authenticated, service_role;

create or replace function public.admin_audit_admins() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public._require_permission('audit.view');
  return coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'name', x.full_name) order by x.full_name, x.id)
    from (select distinct p.id, p.full_name from public.admin_audit_log l
          join public.profiles p on p.id = l.admin_id) x), '[]'::jsonb);
end $$;
revoke execute on function public.admin_audit_admins() from public, anon;
grant execute on function public.admin_audit_admins() to authenticated, service_role;
