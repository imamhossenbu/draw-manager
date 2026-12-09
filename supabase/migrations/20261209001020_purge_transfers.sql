-- Task 11 fix round 2: purge must clear share_transfers that reference the setup/pending
-- memberships it deletes (from_member / to_member have no ON DELETE action).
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
      create temp table if not exists _purge_members (id uuid) on commit drop;
      truncate _purge_members;
      insert into _purge_members
        select m.id from public.committee_members m
         where m.user_id = r.user_id
           and (m.status = 'pending'
                or exists (select 1 from public.committees c where c.id = m.committee_id and c.status = 'setup'));
      delete from public.share_transfers
       where from_member in (select id from _purge_members) or to_member in (select id from _purge_members);
      delete from public.committee_members where id in (select id from _purge_members);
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
