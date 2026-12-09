-- Notifications (written by triggers), push via pg_net, daily reminders, device tokens.
-- Vault secrets push_url / push_secret enable push; without them _push is a no-op.
create extension if not exists pg_net;
create extension if not exists pg_cron;

create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  committee_id uuid references public.committees(id) on delete cascade,
  kind text not null check (kind in ('join_request','join_approved','join_rejected','payment_recorded',
    'draw_excluded','draw_result','draw_cancelled','date_changed','payout_given','reminder_due','draw_today','manager_changed')),
  data jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  read_at timestamptz
);
create index notifications_user_idx on public.notifications (user_id, created_at desc);

alter table public.notifications enable row level security;
create policy notifications_select_own on public.notifications for select to authenticated
  using (user_id = (select auth.uid()));
revoke all on public.notifications from anon, authenticated;
grant select on public.notifications to authenticated;
grant select, insert, update, delete on public.notifications to service_role;

-- ---------- push ----------
create or replace function public._push(p_payload jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare v_url text; v_secret text;
begin
  select decrypted_secret into v_url from vault.decrypted_secrets where name = 'push_url';
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'push_secret';
  if v_url is null or v_secret is null then return; end if;
  perform net.http_post(url := v_url, body := p_payload,
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', v_secret),
    timeout_milliseconds := 10000);
exception when others then
  raise warning 'push enqueue failed: %', sqlerrm;
end $$;
revoke execute on function public._push(jsonb) from public, anon, authenticated;

create or replace function public._on_notifications_push() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_ids uuid[];
begin
  select array_agg(id) into v_ids from new_rows;
  if v_ids is not null then
    perform public._push(jsonb_build_object('kind', 'notifications', 'ids', to_jsonb(v_ids)));
  end if;
  return null;
end $$;
create trigger notifications_push after insert on public.notifications
  referencing new table as new_rows for each statement execute function public._on_notifications_push();

-- ---------- helpers ----------
-- all approved app users of a committee (offline members have no user_id)
create or replace function public._notify_committee(p_committee uuid, p_kind text, p_data jsonb) returns void
language sql security definer set search_path = '' as $$
  insert into public.notifications (user_id, committee_id, kind, data)
  select distinct m.user_id, p_committee, p_kind, p_data
  from public.committee_members m
  where m.committee_id = p_committee and m.user_id is not null and m.status = 'approved'
$$;
revoke execute on function public._notify_committee(uuid, text, jsonb) from public, anon, authenticated;

create or replace function public._notify_user(p_user uuid, p_committee uuid, p_kind text, p_data jsonb) returns void
language sql security definer set search_path = '' as $$
  insert into public.notifications (user_id, committee_id, kind, data)
  select p_user, p_committee, p_kind, p_data where p_user is not null
$$;
revoke execute on function public._notify_user(uuid, uuid, text, jsonb) from public, anon, authenticated;

-- ---------- triggers ----------
create or replace function public._tg_member_notify() returns trigger
language plpgsql security definer set search_path = '' as $$
declare c public.committees;
begin
  select * into c from public.committees where id = new.committee_id;
  if new.user_id is null then return null; end if;
  if new.status = 'pending' and (tg_op = 'INSERT' or old.status is distinct from 'pending') then
    perform public._notify_user(c.manager_id, c.id, 'join_request',
      jsonb_build_object('committee_name', c.name, 'display_name', new.display_name, 'member_id', new.id));
  elsif tg_op = 'UPDATE' and old.status = 'pending' and new.status = 'approved' then
    perform public._notify_user(new.user_id, c.id, 'join_approved', jsonb_build_object('committee_name', c.name));
  elsif tg_op = 'UPDATE' and old.status = 'pending' and new.status = 'rejected' then
    perform public._notify_user(new.user_id, c.id, 'join_rejected', jsonb_build_object('committee_name', c.name));
  end if;
  return null;
end $$;
create trigger committee_members_notify_ins after insert on public.committee_members
  for each row execute function public._tg_member_notify();
create trigger committee_members_notify_upd after update of status on public.committee_members
  for each row execute function public._tg_member_notify();

create or replace function public._tg_payment_notify() returns trigger
language plpgsql security definer set search_path = '' as $$
declare c public.committees; s public.shares; r public.rounds; v_user uuid;
begin
  select * into c from public.committees where id = new.committee_id;
  select * into s from public.shares where id = new.share_id;
  select * into r from public.rounds where id = new.round_id;
  select user_id into v_user from public.committee_members where id = s.member_id and status = 'approved';
  perform public._notify_user(v_user, c.id, 'payment_recorded', jsonb_build_object(
    'committee_name', c.name, 'round_number', r.number, 'label', s.label, 'amount', new.amount, 'paid_on', new.paid_on));
  return null;
end $$;
create trigger payments_notify after insert on public.payments
  for each row execute function public._tg_payment_notify();

create or replace function public._tg_round_notify() returns trigger
language plpgsql security definer set search_path = '' as $$
declare c public.committees; v_label text; v_user uuid; x record;
begin
  select * into c from public.committees where id = new.committee_id;
  if old.status = 'upcoming' and new.status = 'drawn' then
    select label into v_label from public.shares where id = new.winner_share_id;
    perform public._notify_committee(c.id, 'draw_result', jsonb_build_object(
      'committee_name', c.name, 'round_number', new.number, 'label', v_label, 'pot', new.pot));
    for x in
      select s.id, s.label, m.user_id from public.shares s
      join public.committee_members m on m.id = s.member_id and m.status = 'approved' and m.user_id is not null
      where s.committee_id = c.id
        and not (s.id = any(coalesce(new.eligible_share_ids, '{}')))
        and not exists (select 1 from public.rounds w where w.committee_id = c.id and w.status = 'drawn' and w.winner_share_id = s.id)
    loop
      perform public._notify_user(x.user_id, c.id, 'draw_excluded', jsonb_build_object(
        'committee_name', c.name, 'round_number', new.number, 'label', x.label));
    end loop;
  elsif old.status = 'upcoming' and new.status = 'upcoming' and old.scheduled_date is distinct from new.scheduled_date then
    perform public._notify_committee(c.id, 'date_changed', jsonb_build_object(
      'committee_name', c.name, 'round_number', new.number, 'scheduled_date', new.scheduled_date,
      'old_date', old.scheduled_date));
  end if;
  if old.payout_given_at is null and new.payout_given_at is not null then
    select label into v_label from public.shares where id = new.winner_share_id;
    select user_id into v_user from public.committee_members where id = new.winner_member_id and status = 'approved';
    perform public._notify_user(v_user, c.id, 'payout_given', jsonb_build_object(
      'committee_name', c.name, 'round_number', new.number, 'label', v_label, 'pot', new.pot,
      'method', new.payout_method));
  end if;
  return null;
end $$;
create trigger rounds_notify after update on public.rounds
  for each row execute function public._tg_round_notify();

create or replace function public._tg_cancel_notify() returns trigger
language plpgsql security definer set search_path = '' as $$
declare c public.committees; r public.rounds;
begin
  select * into c from public.committees where id = new.committee_id;
  select * into r from public.rounds where id = new.round_id;
  perform public._notify_committee(c.id, 'draw_cancelled', jsonb_build_object(
    'committee_name', c.name, 'round_number', r.number, 'reason', new.reason));
  return null;
end $$;
create trigger cancelled_draws_notify after insert on public.cancelled_draws
  for each row execute function public._tg_cancel_notify();

create or replace function public._tg_manager_notify() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_name text;
begin
  select display_name into v_name from public.committee_members
    where committee_id = new.id and user_id = new.manager_id limit 1;
  perform public._notify_committee(new.id, 'manager_changed', jsonb_build_object(
    'committee_name', new.name, 'manager_name', v_name));
  return null;
end $$;
create trigger committees_manager_notify after update of manager_id on public.committees
  for each row when (old.manager_id is distinct from new.manager_id)
  execute function public._tg_manager_notify();

-- ---------- RPCs ----------
create or replace function public.mark_notifications_read(p_ids uuid[]) returns void
language plpgsql security definer set search_path = '' as $$
declare u uuid := public._require_auth();
begin
  update public.notifications set read_at = now()
  where id = any(coalesce(p_ids, '{}')) and user_id = u and read_at is null;
end $$;

create or replace function public.register_device_token(p_token text, p_platform text, p_app_version text) returns void
language plpgsql security definer set search_path = '' as $$
declare u uuid := public._require_auth();
begin
  if p_token is null or btrim(p_token) = '' then
    raise exception 'Token is required' using hint = 'INVALID_TOKEN';
  end if;
  if p_platform is null or p_platform not in ('android', 'ios', 'web') then
    raise exception 'Invalid platform' using hint = 'INVALID_PLATFORM';
  end if;
  insert into public.device_tokens (user_id, token, platform, app_version)
  values (u, p_token, p_platform, p_app_version)
  on conflict (token) do update
    set user_id = excluded.user_id, platform = excluded.platform, app_version = excluded.app_version;
end $$;

revoke execute on function public.mark_notifications_read(uuid[]), public.register_device_token(text, text, text)
  from public, anon;
grant execute on function public.mark_notifications_read(uuid[]), public.register_device_token(text, text, text)
  to authenticated, service_role;

-- ---------- reminders (service role / cron only) ----------
create or replace function public._send_reminders(p_today date) returns void
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.notifications (user_id, committee_id, kind, data)
  select distinct m.user_id, c.id, 'reminder_due', jsonb_build_object(
    'committee_name', c.name, 'round_number', r.number, 'label', s.label,
    'amount', c.installment, 'scheduled_date', r.scheduled_date)
  from public.rounds r
  join public.committees c on c.id = r.committee_id and c.status = 'running' and not c.is_blocked
  join public.shares s on s.committee_id = c.id
  join public.committee_members m on m.id = s.member_id and m.status = 'approved' and m.user_id is not null
  where r.status = 'upcoming' and r.scheduled_date in (p_today, p_today + 2)
    and not exists (select 1 from public.payments p where p.round_id = r.id and p.share_id = s.id)
    and not exists (select 1 from public.rounds w where w.committee_id = c.id and w.status = 'drawn' and w.winner_share_id = s.id);

  insert into public.notifications (user_id, committee_id, kind, data)
  select distinct m.user_id, c.id, 'draw_today', jsonb_build_object(
    'committee_name', c.name, 'round_number', r.number, 'scheduled_date', r.scheduled_date)
  from public.rounds r
  join public.committees c on c.id = r.committee_id and c.status = 'running' and not c.is_blocked
  join public.committee_members m on m.committee_id = c.id and m.status = 'approved' and m.user_id is not null
  where r.status = 'upcoming' and r.scheduled_date = p_today;
end $$;
revoke execute on function public._send_reminders(date) from public, anon, authenticated;
grant execute on function public._send_reminders(date) to service_role;

-- 03:00 UTC = 09:00 Dhaka; fixed job name keeps this re-runnable
do $$ begin
  if exists (select 1 from cron.job where jobname = 'draw-reminders') then
    perform cron.unschedule('draw-reminders');
  end if;
end $$;
select cron.schedule('draw-reminders', '0 3 * * *',
  $$select public._send_reminders((now() at time zone 'Asia/Dhaka')::date)$$);
