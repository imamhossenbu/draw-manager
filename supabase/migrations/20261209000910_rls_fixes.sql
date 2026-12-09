-- Fix round 1: hide member phones, harden views and default grants, realtime payment_log.

-- Phones are visible to the manager only, through an RPC. Column-level select without phone.
revoke select on public.committee_members from authenticated;
grant select (id, committee_id, user_id, display_name, role, status, requested_at, approved_at)
  on public.committee_members to authenticated;

create or replace function public.committee_member_contacts(p_committee_id uuid)
returns table (member_id uuid, phone text)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public._assert_manager(p_committee_id);
  return query select m.id, m.phone from public.committee_members m where m.committee_id = p_committee_id;
end $$;
revoke execute on function public.committee_member_contacts(uuid) from public, anon;
grant execute on function public.committee_member_contacts(uuid) to authenticated;

-- Views: security_barrier so caller predicates cannot be pushed below the membership filter.
create or replace view public.payments_public with (security_barrier = true) as
  select p.id, p.committee_id, p.round_id, p.share_id, p.amount, p.paid_on, p.method,
         p.recorded_by, p.created_at, p.updated_at
  from public.payments p
  where public.is_committee_member(p.committee_id);

create or replace view public.member_profiles with (security_barrier = true) as
  select pr.id, pr.full_name, pr.avatar_url
  from public.profiles pr
  where pr.id = auth.uid()
     or exists (
       select 1 from public.committee_members me
       join public.committee_members them on them.committee_id = me.committee_id
       where me.user_id = auth.uid() and me.status = 'approved'
         and them.user_id = pr.id and them.status = 'approved');
revoke all on public.payments_public, public.member_profiles from public, anon, authenticated;
grant select on public.payments_public, public.member_profiles to authenticated, service_role;

-- Future tables must not inherit Supabase's default grants.
alter default privileges in schema public revoke all on tables from anon, authenticated;
alter default privileges for role postgres in schema public revoke all on tables from anon, authenticated;

-- Live payment updates for members.
do $$
begin
  if not exists (select 1 from pg_publication_tables
                 where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'payment_log') then
    alter publication supabase_realtime add table public.payment_log;
  end if;
end $$;
