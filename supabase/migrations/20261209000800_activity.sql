-- Manager-only audit trail of every change to the core tables.
create table public.activity_log (
  id uuid primary key default gen_random_uuid(),
  committee_id uuid not null,   -- no FK: the trail must outlive deleted committees
  actor_id uuid,                -- auth.uid(); null for service / cron
  table_name text not null,
  row_id uuid,
  action text not null check (action in ('insert', 'update', 'delete')),
  old_data jsonb,
  new_data jsonb,
  created_at timestamptz not null default now()
);
create index activity_log_committee_idx on public.activity_log (committee_id, created_at desc);
alter table public.activity_log enable row level security;
create policy activity_log_select on public.activity_log for select to authenticated
  using (public.is_committee_manager(committee_id));
revoke all on public.activity_log from public, anon, authenticated;
grant select on public.activity_log to authenticated;
grant select, insert, update, delete on public.activity_log to service_role;

-- No exception guard on purpose: an incomplete audit trail is worse than a failed write.
create or replace function public._activity_log() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_old jsonb; v_new jsonb; v_row jsonb; v_committee uuid;
begin
  if tg_op <> 'INSERT' then v_old := to_jsonb(old); end if;
  if tg_op <> 'DELETE' then v_new := to_jsonb(new); end if;
  v_row := coalesce(v_new, v_old);
  v_committee := case when tg_table_name = 'committees' then (v_row ->> 'id')::uuid
                      else (v_row ->> 'committee_id')::uuid end;
  insert into public.activity_log (committee_id, actor_id, table_name, row_id, action, old_data, new_data)
  values (v_committee, auth.uid(), tg_table_name, (v_row ->> 'id')::uuid, lower(tg_op), v_old, v_new);
  return null;
end $$;
revoke execute on function public._activity_log() from public, anon, authenticated;

do $$
declare t text;
begin
  foreach t in array array['committees', 'committee_members', 'shares', 'rounds', 'payments', 'cancelled_draws', 'share_transfers'] loop
    execute format('create trigger %I after insert or update or delete on public.%I for each row execute function public._activity_log()',
                   t || '_activity', t);
  end loop;
end $$;
