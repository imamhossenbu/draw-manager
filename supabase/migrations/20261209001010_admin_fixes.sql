-- Task 11 fix round 1.

-- I-1: audit log stays append-only, but the FK "on delete set null" (admin_id -> null) is allowed.
create or replace function public.forbid_change() returns trigger
language plpgsql set search_path = '' as $$
begin
  if tg_op = 'UPDATE' and (to_jsonb(new) - 'admin_id') = (to_jsonb(old) - 'admin_id') and new.admin_id is null then
    return new;
  end if;
  raise exception '% is append-only', tg_table_name;
end $$;

-- I-3: admin tables are read-only for authenticated; writes go through (future) validated RPCs.
drop policy admin_roles_write on public.admin_roles;
drop policy admins_write on public.admins;
drop policy app_config_update on public.app_config;
revoke insert, update, delete on public.admin_roles, public.admins, public.app_config from authenticated;

-- #7: anon reads app_config by column, without updated_by.
revoke select on public.app_config from anon;
grant select (id, latest_version, min_version, soft_update, maintenance, maintenance_message,
  maintenance_until, feature_flags, privacy_url, terms_url, support_whatsapp, support_email, updated_at)
  on public.app_config to anon;

-- #4: no manager_changed notification when the manager is removed (purge).
drop trigger committees_manager_notify on public.committees;
create trigger committees_manager_notify after update of manager_id on public.committees
  for each row when (old.manager_id is distinct from new.manager_id and new.manager_id is not null)
  execute function public._tg_manager_notify();

-- I-2, #5: purge
create or replace function public.purge_due_accounts() returns int
language plpgsql security definer set search_path = '' as $$
declare r record; n int := 0;
begin
  for r in select user_id from public.deletion_requests where purge_after <= now() loop
    begin
      if exists (select 1 from public.committees where manager_id = r.user_id and status in ('setup', 'running')) then
        continue;
      end if;
      if exists (select 1 from public.admins a join public.admin_roles ro on ro.id = a.role_id
                 where a.user_id = r.user_id and ro.is_locked and a.disabled_at is null)
         and not exists (select 1 from public.admins a join public.admin_roles ro on ro.id = a.role_id
                 where a.user_id <> r.user_id and ro.is_locked and a.disabled_at is null) then
        raise warning 'purge skipped for %: last active Super Admin', r.user_id;
        continue;
      end if;
      set constraints public.admins_keep_super_admin immediate;
      -- pending requests, and memberships in setup committees (shares cascade), are removed
      delete from public.committee_members m
       where m.user_id = r.user_id
         and (m.status = 'pending'
              or exists (select 1 from public.committees c where c.id = m.committee_id and c.status = 'setup'));
      update public.committee_members set user_id = null, display_name = 'সাবেক সদস্য', phone = null
       where user_id = r.user_id;
      delete from public.admins where user_id = r.user_id;
      delete from auth.users where id = r.user_id;
      set constraints public.admins_keep_super_admin deferred;
      n := n + 1;
    exception when others then
      raise warning 'purge failed for %: %', r.user_id, sqlerrm;
    end;
  end loop;
  return n;
end $$;
revoke execute on function public.purge_due_accounts() from public, anon, authenticated;
grant execute on function public.purge_due_accounts() to service_role;
