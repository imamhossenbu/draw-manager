-- Views for member-safe reads, lockdown of direct writes, anon, realtime.

-- Plain views owned by the migration role (not security_invoker): they read the base
-- tables past RLS, so each carries its own is_committee_member filter.
create or replace view public.payments_public as
  select p.id, p.committee_id, p.round_id, p.share_id, p.amount, p.paid_on, p.method,
         p.recorded_by, p.created_at, p.updated_at
  from public.payments p
  where public.is_committee_member(p.committee_id);

create or replace view public.member_profiles as
  select pr.id, pr.full_name, pr.avatar_url
  from public.profiles pr
  where pr.id = auth.uid()
     or exists (
       select 1 from public.committee_members me
       join public.committee_members them on them.committee_id = me.committee_id
       where me.user_id = auth.uid() and me.status = 'approved'
         and them.user_id = pr.id and them.status = 'approved');

revoke all on public.payments_public, public.member_profiles from public, anon, authenticated;
grant select on public.payments_public, public.member_profiles to authenticated;
grant select on public.payments_public, public.member_profiles to service_role;

-- App writes go only through RPCs: authenticated keeps SELECT (RLS-filtered) and nothing else.
revoke all on public.committees, public.committee_members, public.shares, public.rounds,
  public.payments, public.payment_log, public.cancelled_draws, public.share_transfers,
  public.profiles, public.notifications, public.activity_log, public.device_tokens
  from anon, authenticated;
grant select on public.committees, public.committee_members, public.shares, public.rounds,
  public.payments, public.payment_log, public.cancelled_draws, public.share_transfers,
  public.profiles, public.notifications, public.activity_log to authenticated;
-- own device tokens only (policy device_tokens_own)
grant select, insert, update, delete on public.device_tokens to authenticated;

-- Realtime (idempotent)
do $$
declare t text;
begin
  if not exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    create publication supabase_realtime;
  end if;
  foreach t in array array['rounds', 'payments', 'notifications'] loop
    if not exists (select 1 from pg_publication_tables
                   where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;
