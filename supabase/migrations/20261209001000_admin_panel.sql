-- Task 11: admin panel tables, account deletion (30-day grace + purge), admin ops RPCs.
-- Trimmed from the mess manager's admin migrations (no tickets / reports / manager chat).

-- ---------- permissions ----------
create or replace function public.admin_permission_keys() returns text[]
language sql immutable set search_path = '' as $$
  select array['committees.view','users.view','users.reset_password','committees.block',
               'committees.set_manager','broadcast','app_control','audit.view','admins.manage']
$$;

create table public.admin_roles (
  id uuid primary key default gen_random_uuid(),
  name text not null unique check (length(trim(name)) between 1 and 40),
  description text,
  is_locked boolean not null default false,  -- Super Admin: all permissions, cannot be edited or deleted
  permissions text[] not null default '{}' check (permissions <@ public.admin_permission_keys()),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create trigger admin_roles_updated_at before update on public.admin_roles
  for each row execute function public.set_updated_at();

create table public.admins (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  role_id uuid not null references public.admin_roles(id) on delete restrict,
  invited_by uuid references public.profiles(id) on delete set null,
  disabled_at timestamptz,
  created_at timestamptz not null default now()
);

insert into public.admin_roles (name, description, is_locked, permissions)
values ('Super Admin', 'সব অনুমতি', true, public.admin_permission_keys());

create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.admins a
                 where a.user_id = (select auth.uid()) and a.disabled_at is null)
$$;

create or replace function public.has_permission(p_key text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.admins a join public.admin_roles r on r.id = a.role_id
    where a.user_id = (select auth.uid()) and a.disabled_at is null
      and (r.is_locked or p_key = any (r.permissions)))
$$;

create or replace function public.protect_admin_roles() returns trigger
language plpgsql set search_path = '' as $$
begin
  if old.is_locked then
    raise exception 'Super Admin ভূমিকা বদলানো বা মোছা যায় না' using hint = 'ROLE_LOCKED';
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end $$;
create trigger admin_roles_protect before update or delete on public.admin_roles
  for each row execute function public.protect_admin_roles();

create or replace function public.protect_last_super_admin() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.admins a join public.admin_roles r on r.id = a.role_id
                 where r.is_locked and a.disabled_at is null)
     and exists (select 1 from public.admins) then
    raise exception 'অন্তত একজন সক্রিয় Super Admin লাগবে' using hint = 'LAST_SUPER_ADMIN';
  end if;
  return null;
end $$;
create constraint trigger admins_keep_super_admin after update or delete on public.admins
  deferrable initially deferred for each row execute function public.protect_last_super_admin();

-- ---------- app config (one row, read before login) ----------
create table public.app_config (
  id smallint primary key default 1 check (id = 1),
  latest_version text not null default '1.0.0',
  min_version text not null default '1.0.0',
  soft_update boolean not null default true,
  maintenance boolean not null default false,
  maintenance_message text,
  maintenance_until timestamptz,
  feature_flags jsonb not null default '{}',
  privacy_url text,
  terms_url text,
  support_whatsapp text,
  support_email text,
  updated_by uuid references public.profiles(id) on delete set null,
  updated_at timestamptz not null default now()
);
create trigger app_config_updated_at before update on public.app_config
  for each row execute function public.set_updated_at();
insert into public.app_config (id) values (1);

-- ---------- broadcasts ----------
create table public.broadcasts (
  id uuid primary key default gen_random_uuid(),
  title text not null check (length(trim(title)) between 1 and 120),
  body text not null check (length(body) <= 1000),
  target text not null check (target in ('all', 'managers', 'committees')),
  committee_ids uuid[] not null default '{}',
  scheduled_at timestamptz not null default now(),
  sent_at timestamptz,
  sent_count int not null default 0,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);

-- ---------- audit log (append-only) ----------
create table public.admin_audit_log (
  id bigint generated always as identity primary key,
  admin_id uuid references public.profiles(id) on delete set null,
  action text not null,
  target_type text,
  target_id text,
  detail jsonb not null default '{}',
  created_at timestamptz not null default now()
);
create index admin_audit_log_created_idx on public.admin_audit_log (created_at desc);
create or replace function public.forbid_change() returns trigger
language plpgsql set search_path = '' as $$
begin raise exception '% is append-only', tg_table_name; end $$;
create trigger admin_audit_log_append_only before update or delete on public.admin_audit_log
  for each row execute function public.forbid_change();

-- ---------- deletion requests ----------
create table public.deletion_requests (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  requested_at timestamptz not null default now(),
  purge_after timestamptz not null default now() + interval '30 days'
);

-- ---------- RLS + grants ----------
alter table public.admin_roles enable row level security;
alter table public.admins enable row level security;
alter table public.app_config enable row level security;
alter table public.broadcasts enable row level security;
alter table public.admin_audit_log enable row level security;
alter table public.deletion_requests enable row level security;

create policy admin_roles_select on public.admin_roles for select to authenticated
  using (public.is_admin());
create policy admin_roles_write on public.admin_roles for all to authenticated
  using (public.has_permission('admins.manage')) with check (public.has_permission('admins.manage'));
create policy admins_select on public.admins for select to authenticated
  using (user_id = (select auth.uid()) or public.has_permission('admins.manage'));
create policy admins_write on public.admins for all to authenticated
  using (public.has_permission('admins.manage')) with check (public.has_permission('admins.manage'));
create policy app_config_select on public.app_config for select to anon, authenticated using (true);
create policy app_config_update on public.app_config for update to authenticated
  using (public.has_permission('app_control')) with check (public.has_permission('app_control'));
create policy broadcasts_all on public.broadcasts for all to authenticated
  using (public.has_permission('broadcast')) with check (public.has_permission('broadcast'));
create policy admin_audit_log_select on public.admin_audit_log for select to authenticated
  using (public.has_permission('audit.view'));
create policy deletion_requests_select on public.deletion_requests for select to authenticated
  using (user_id = (select auth.uid()) or public.has_permission('users.view'));

grant select, insert, update, delete on public.admin_roles, public.admins, public.broadcasts to authenticated;
grant select on public.app_config to anon;
grant select, update on public.app_config to authenticated;
grant select on public.admin_audit_log, public.deletion_requests to authenticated;
grant all on public.admin_roles, public.admins, public.app_config, public.broadcasts,
  public.admin_audit_log, public.deletion_requests to service_role;
grant execute on function public.is_admin(), public.has_permission(text) to authenticated, service_role;
revoke execute on function public.admin_permission_keys() from public, anon;
grant execute on function public.admin_permission_keys() to authenticated, service_role;

-- ---------- helpers ----------
create or replace function public._audit(p_action text, p_target_type text, p_target_id text, p_detail jsonb default '{}')
returns void language sql security definer set search_path = '' as $$
  insert into public.admin_audit_log (admin_id, action, target_type, target_id, detail)
  values ((select auth.uid()), p_action, p_target_type, p_target_id, coalesce(p_detail, '{}'))
$$;
revoke execute on function public._audit(text, text, text, jsonb) from public, anon, authenticated;

create or replace function public._require_permission(p_key text) returns void
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public._require_auth();
  if not public.is_admin() then
    raise exception 'শুধু অ্যাডমিন করতে পারবেন' using hint = 'NOT_ADMIN';
  end if;
  if not public.has_permission(p_key) then
    raise exception 'এই অনুমতি নেই' using hint = 'NO_PERMISSION';
  end if;
end $$;
revoke execute on function public._require_permission(text) from public, anon, authenticated;

create or replace function public.admin_me() returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('user_id', a.user_id, 'name', p.full_name, 'role', r.name, 'is_super', r.is_locked,
    'permissions', case when r.is_locked then to_jsonb(public.admin_permission_keys()) else to_jsonb(r.permissions) end)
  from public.admins a join public.admin_roles r on r.id = a.role_id
  join public.profiles p on p.id = a.user_id
  where a.user_id = (select auth.uid()) and a.disabled_at is null
$$;

-- ---------- admin ops (wrap the service_role-only helpers from 0600) ----------
create or replace function public.admin_block_committee(p_committee_id uuid, p_blocked boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public._require_permission('committees.block');
  if not exists (select 1 from public.committees where id = p_committee_id) then
    raise exception 'কমিটি পাওয়া যায়নি' using hint = 'NOT_FOUND';
  end if;
  perform public.set_committee_blocked(p_committee_id, p_blocked);
  perform public._audit(case when coalesce(p_blocked, false) then 'committee.block' else 'committee.unblock' end,
    'committee', p_committee_id::text, '{}');
end $$;

create or replace function public.admin_change_manager(p_committee_id uuid, p_new_manager uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare v_member uuid; v_old uuid;
begin
  perform public._require_permission('committees.set_manager');
  select manager_id into v_old from public.committees where id = p_committee_id;
  if not found then
    raise exception 'কমিটি পাওয়া যায়নি' using hint = 'NOT_FOUND';
  end if;
  select id into v_member from public.committee_members
   where committee_id = p_committee_id and user_id = p_new_manager and status = 'approved';
  if v_member is null then
    raise exception 'নতুন ম্যানেজারকে কমিটির অনুমোদিত সদস্য হতে হবে' using hint = 'NOT_MEMBER';
  end if;
  perform public.admin_set_manager(p_committee_id, v_member);
  perform public._audit('committee.set_manager', 'committee', p_committee_id::text,
    jsonb_build_object('from', v_old, 'to', p_new_manager));
end $$;

-- ---------- purge must be able to delete a user without losing committee history ----------
alter table public.committees alter column manager_id drop not null;
alter table public.committees drop constraint committees_manager_id_fkey;
alter table public.committees add constraint committees_manager_id_fkey
  foreign key (manager_id) references public.profiles(id) on delete set null;
alter table public.share_transfers drop constraint share_transfers_by_fkey;
alter table public.share_transfers add constraint share_transfers_by_fkey
  foreign key (by) references public.profiles(id) on delete set null;
alter table public.committee_members drop constraint committee_members_user_id_fkey;
alter table public.committee_members add constraint committee_members_user_id_fkey
  foreign key (user_id) references public.profiles(id) on delete set null;

-- ---------- account deletion ----------
create or replace function public.request_account_deletion() returns timestamptz
language plpgsql security definer set search_path = '' as $$
declare v uuid := public._require_auth(); w timestamptz;
begin
  if exists (select 1 from public.committees where manager_id = v and status in ('setup', 'running')) then
    raise exception 'আগে অন্য কাউকে ম্যানেজার করুন বা কমিটি শেষ করুন' using hint = 'SOLE_MANAGER';
  end if;
  insert into public.deletion_requests (user_id) values (v)
  on conflict (user_id) do update set requested_at = now(), purge_after = now() + interval '30 days'
  returning purge_after into w;
  return w;
end $$;

create or replace function public.cancel_account_deletion() returns void
language plpgsql security definer set search_path = '' as $$
begin
  delete from public.deletion_requests where user_id = public._require_auth();
end $$;

-- cron / service_role: delete accounts past the grace period. A user who (again) manages a
-- setup/running committee, or any single failure, is skipped; the rest still go through.
create or replace function public.purge_due_accounts() returns int
language plpgsql security definer set search_path = '' as $$
declare r record; n int := 0;
begin
  for r in select user_id from public.deletion_requests where purge_after <= now() loop
    begin
      if exists (select 1 from public.committees where manager_id = r.user_id and status in ('setup', 'running')) then
        continue;
      end if;
      update public.committee_members set user_id = null, display_name = 'সাবেক সদস্য', phone = null
       where user_id = r.user_id;
      delete from public.admins where user_id = r.user_id;
      delete from auth.users where id = r.user_id;   -- cascades profile, tokens, notifications, request
      n := n + 1;
    exception when others then
      raise warning 'purge failed for %: %', r.user_id, sqlerrm;
    end;
  end loop;
  return n;
end $$;

revoke execute on function public.admin_me(), public.admin_block_committee(uuid, boolean),
  public.admin_change_manager(uuid, uuid), public.request_account_deletion(),
  public.cancel_account_deletion(), public.purge_due_accounts() from public, anon, authenticated;
grant execute on function public.admin_me(), public.admin_block_committee(uuid, boolean),
  public.admin_change_manager(uuid, uuid), public.request_account_deletion(),
  public.cancel_account_deletion() to authenticated, service_role;
grant execute on function public.purge_due_accounts() to service_role;

-- daily 02:30 Bangladesh time
do $$ begin
  if exists (select 1 from cron.job where jobname = 'purge-deleted-accounts') then
    perform cron.unschedule('purge-deleted-accounts');
  end if;
end $$;
select cron.schedule('purge-deleted-accounts', '30 20 * * *', $$select public.purge_due_accounts()$$);
