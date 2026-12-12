-- Daily instalment (দৈনিক কিস্তি) committees.
-- Idempotent: safe to run more than once.

-- =====================================================================
-- Task 1: schema, create/start committee, period helpers
-- =====================================================================

-- ---------- committees: mode and fixed draw amount ----------
alter table public.committees add column if not exists kisti_mode text not null default 'per_draw';
alter table public.committees add column if not exists draw_amount int;
alter table public.committees drop constraint if exists committees_kisti_mode_check;
alter table public.committees add constraint committees_kisti_mode_check check (kisti_mode in ('per_draw', 'daily'));
alter table public.committees drop constraint if exists committees_draw_amount_check;
alter table public.committees add constraint committees_draw_amount_check check (draw_amount > 0);
alter table public.committees drop constraint if exists committees_daily_draw_amount_check;
alter table public.committees add constraint committees_daily_draw_amount_check
  check (kisti_mode <> 'daily' or draw_amount is not null);

-- ---------- payments: for_date, uniqueness per mode ----------
alter table public.payments add column if not exists for_date date;

-- The inline unique (round_id, share_id) has a generated name: look it up.
do $$
declare n text;
begin
  for n in
    select con.conname from pg_constraint con
    where con.conrelid = 'public.payments'::regclass and con.contype = 'u'
      and (select array_agg(a.attname::text order by a.attname) from unnest(con.conkey) k
           join pg_attribute a on a.attrelid = con.conrelid and a.attnum = k) = array['round_id', 'share_id']
  loop
    execute format('alter table public.payments drop constraint %I', n);
  end loop;
end $$;
create unique index if not exists payments_round_share_uq on public.payments (round_id, share_id) where for_date is null;
create unique index if not exists payments_share_day_uq on public.payments (share_id, for_date) where for_date is not null;

-- for_date is set exactly when the committee is daily (a check cannot read committees).
create or replace function public._payments_for_date_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_mode text;
begin
  select kisti_mode into v_mode from public.committees where id = new.committee_id;
  if (new.for_date is null) <> (v_mode = 'per_draw') then
    raise exception 'Instalment day does not match the committee mode' using hint = 'WRONG_KISTI_MODE';
  end if;
  return new;
end $$;
revoke execute on function public._payments_for_date_guard() from public, anon, authenticated;
drop trigger if exists payments_for_date_guard on public.payments;
create trigger payments_for_date_guard before insert or update of for_date, committee_id on public.payments
  for each row execute function public._payments_for_date_guard();

-- Refuses the call when the committee is not in the expected kisti mode.
create or replace function public._assert_kisti_mode(p_committee uuid, p_mode text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if (select kisti_mode from public.committees where id = p_committee) is distinct from p_mode then
    raise exception 'Wrong kisti mode for this committee' using hint = 'WRONG_KISTI_MODE';
  end if;
end $$;
revoke execute on function public._assert_kisti_mode(uuid, text) from public, anon, authenticated;

-- per_draw only (otherwise identical to 20261209000400).
create or replace function public.record_payment(p_round uuid, p_share uuid, p_paid_on date, p_method text,
  p_txn text default null, p_note text default null) returns uuid
language plpgsql security definer set search_path = '' as $$
declare r public.rounds; s public.shares; v_amount int; v_id uuid;
begin
  perform public._require_auth();
  select * into r from public.rounds where id = p_round;
  select * into s from public.shares where id = p_share;
  if r.id is null or s.id is null then raise exception 'Round or share not found' using hint = 'NOT_MEMBER'; end if;
  if r.committee_id <> s.committee_id then raise exception 'Share is not in this committee' using hint = 'NOT_MEMBER'; end if;
  v_amount := public._payment_guard(r.committee_id, p_paid_on, p_method);
  perform public._assert_kisti_mode(r.committee_id, 'per_draw');
  begin
    insert into public.payments (committee_id, round_id, share_id, amount, paid_on, method, txn_id, note, recorded_by)
    values (r.committee_id, p_round, p_share, v_amount, p_paid_on, p_method, p_txn, p_note, auth.uid())
    returning id into v_id;
  exception when unique_violation then
    raise exception 'Already paid' using hint = 'ALREADY_PAID';
  end;
  return v_id;
end $$;

-- per_draw only; the partial index needs its predicate in ON CONFLICT (otherwise identical to 20261209000400).
create or replace function public.record_payments_bulk(p_round uuid, p_shares uuid[], p_paid_on date, p_method text) returns int
language plpgsql security definer set search_path = '' as $$
declare r public.rounds; v_amount int; v_n int;
begin
  perform public._require_auth();
  select * into r from public.rounds where id = p_round;
  if r.id is null then raise exception 'Round not found' using hint = 'NOT_MEMBER'; end if;
  v_amount := public._payment_guard(r.committee_id, p_paid_on, p_method);
  perform public._assert_kisti_mode(r.committee_id, 'per_draw');
  if exists (select 1 from unnest(p_shares) u(id)
             where not exists (select 1 from public.shares s where s.id = u.id and s.committee_id = r.committee_id)) then
    raise exception 'Share is not in this committee' using hint = 'NOT_MEMBER';
  end if;
  insert into public.payments (committee_id, round_id, share_id, amount, paid_on, method, recorded_by)
    select r.committee_id, p_round, x, v_amount, p_paid_on, p_method, auth.uid()
    from (select distinct unnest(p_shares) x) d
    on conflict (round_id, share_id) where for_date is null do nothing;
  get diagnostics v_n = row_count;
  return v_n;
end $$;

-- ---------- payment_log: for_date ----------
alter table public.payment_log add column if not exists for_date date;

create or replace function public._payments_log() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'DELETE' then
    insert into public.payment_log (committee_id, round_id, share_id, actor_id, action, amount, paid_on, method, for_date)
    values (old.committee_id, old.round_id, old.share_id, auth.uid(), 'delete', old.amount, old.paid_on, old.method, old.for_date);
    return old;
  elsif tg_op = 'UPDATE' then
    if (old.amount, old.paid_on, old.method, old.round_id, old.share_id, old.txn_id, old.note, old.for_date)
       is not distinct from (new.amount, new.paid_on, new.method, new.round_id, new.share_id, new.txn_id, new.note, new.for_date) then
      return new;
    end if;
    insert into public.payment_log (committee_id, round_id, share_id, actor_id, action, amount, paid_on, old_paid_on, method, for_date)
    values (new.committee_id, new.round_id, new.share_id, auth.uid(), 'update', new.amount, new.paid_on, old.paid_on, new.method, new.for_date);
    return new;
  end if;
  insert into public.payment_log (committee_id, round_id, share_id, actor_id, action, amount, paid_on, method, for_date)
  values (new.committee_id, new.round_id, new.share_id, auth.uid(), 'insert', new.amount, new.paid_on, new.method, new.for_date);
  return new;
end $$;

-- ---------- payments_public: for_date (new columns go last) ----------
create or replace view public.payments_public with (security_barrier = true) as
  select p.id, p.committee_id, p.round_id, p.share_id, p.amount, p.paid_on, p.method,
         p.recorded_by, p.created_at, p.updated_at, p.for_date
  from public.payments p
  where public.is_committee_member(p.committee_id);
revoke all on public.payments_public from public, anon, authenticated;
grant select on public.payments_public to authenticated, service_role;

-- ---------- notifications: pot_changed ----------
do $$
declare n text;
begin
  for n in
    select con.conname from pg_constraint con
    where con.conrelid = 'public.notifications'::regclass and con.contype = 'c'
      and pg_get_constraintdef(con.oid) like '%kind%'
  loop
    execute format('alter table public.notifications drop constraint %I', n);
  end loop;
end $$;
alter table public.notifications add constraint notifications_kind_check check (kind in ('join_request','join_approved',
  'join_rejected','payment_recorded','draw_excluded','draw_result','draw_cancelled','date_changed','payout_given',
  'reminder_due','draw_today','manager_changed','pot_changed'));

-- ---------- helpers: Dhaka today and draw periods ----------
create or replace function public._dhaka_today() returns date
language sql stable set search_path = '' as $$
  select (now() at time zone 'Asia/Dhaka')::date;
$$;

-- Round 1: start day (Dhaka) .. its scheduled_date. Later rounds: previous scheduled_date + 1 .. own scheduled_date.
-- Both ends inclusive; always by scheduled_date, never by when the draw actually happened.
create or replace function public._round_period(p_round uuid) returns table(from_day date, to_day date)
language sql stable set search_path = '' as $$
  select coalesce(
           (select p.scheduled_date + 1 from public.rounds p
             where p.committee_id = r.committee_id and p.number < r.number order by p.number desc limit 1),
           (c.started_at at time zone 'Asia/Dhaka')::date),
         r.scheduled_date
  from public.rounds r join public.committees c on c.id = r.committee_id
  where r.id = p_round;
$$;

-- The round whose period holds p_day; null outside every period.
create or replace function public._round_for_day(p_committee uuid, p_day date) returns uuid
language sql stable set search_path = '' as $$
  select x.id from (
    select r.id, r.number, r.scheduled_date,
           coalesce(lag(r.scheduled_date) over (order by r.number) + 1,
                    (c.started_at at time zone 'Asia/Dhaka')::date) as from_day
    from public.rounds r join public.committees c on c.id = r.committee_id
    where r.committee_id = p_committee
  ) x
  where p_day between x.from_day and x.scheduled_date
  order by x.number
  limit 1;
$$;

revoke execute on function public._dhaka_today(), public._round_period(uuid), public._round_for_day(uuid, date) from public, anon;
grant execute on function public._dhaka_today(), public._round_period(uuid), public._round_for_day(uuid, date)
  to authenticated, service_role;

-- ---------- create_committee: kisti mode and draw amount ----------
drop function if exists public.create_committee(text, int, public.cadence_kind, int, date, public.unpaid_rule);
create or replace function public.create_committee(p_name text, p_installment int, p_cadence public.cadence_kind,
  p_cadence_value int, p_first_draw date, p_unpaid_rule public.unpaid_rule,
  p_kisti_mode text default 'per_draw', p_draw_amount int default null) returns uuid
language plpgsql security definer set search_path = '' as $$
declare u uuid := public._require_auth(); v_name text := nullif(btrim(coalesce(p_name, '')), ''); v_id uuid; v_pname text;
  v_mode text := coalesce(p_kisti_mode, 'per_draw');
begin
  if v_name is null then raise exception 'Committee name is required' using hint = 'INVALID_NAME'; end if;
  if p_installment is null or p_installment <= 0 then raise exception 'Installment must be positive' using hint = 'INVALID_AMOUNT'; end if;
  if p_cadence_value is null or p_first_draw is null
     or (p_cadence = 'monthly_day' and p_cadence_value not between 1 and 31)
     or (p_cadence = 'every_n_days' and p_cadence_value < 1) then
    raise exception 'Invalid cadence' using hint = 'INVALID_CADENCE';
  end if;
  if v_mode not in ('per_draw', 'daily') then raise exception 'Invalid kisti mode' using hint = 'INVALID_CADENCE'; end if;
  if v_mode = 'daily' and (p_draw_amount is null or p_draw_amount <= 0) then
    raise exception 'Draw amount must be positive' using hint = 'INVALID_AMOUNT';
  end if;
  select full_name into v_pname from public.profiles where id = u;
  insert into public.committees (name, installment, cadence, cadence_value, first_draw_date, unpaid_rule, join_code, manager_id,
                                 kisti_mode, draw_amount)
    values (v_name, p_installment, p_cadence, p_cadence_value, p_first_draw, coalesce(p_unpaid_rule, 'exclude'),
            public._gen_join_code(), u, v_mode, case when v_mode = 'daily' then p_draw_amount end) returning id into v_id;
  insert into public.committee_members (committee_id, user_id, display_name, phone, role, status, approved_at)
    select v_id, u, coalesce(nullif(v_pname, ''), 'Manager'), phone, 'manager', 'approved', now() from public.profiles where id = u;
  return v_id;
end $$;
revoke execute on function public.create_committee(text, int, public.cadence_kind, int, date, public.unpaid_rule, text, int)
  from public, anon;
grant execute on function public.create_committee(text, int, public.cadence_kind, int, date, public.unpaid_rule, text, int)
  to authenticated, service_role;

-- ---------- start_committee: optional new first draw; daily pot = draw_amount ----------
drop function if exists public.start_committee(uuid);
create or replace function public.start_committee(p_committee uuid, p_first_draw date default null) returns int
language plpgsql security definer set search_path = '' as $$
declare
  c public.committees; v_shares int; v_dates date[];
begin
  perform public._assert_manager(p_committee);
  select * into c from public.committees where id = p_committee for update;
  if c.status <> 'setup' then raise exception 'Committee already started' using hint = 'COMMITTEE_NOT_SETUP'; end if;
  if p_first_draw is not null then
    update public.committees set first_draw_date = p_first_draw where id = p_committee;
    c.first_draw_date := p_first_draw;
  end if;
  if c.kisti_mode = 'daily' and c.first_draw_date < public._dhaka_today() then
    raise exception 'First draw is before the start day' using hint = 'FIRST_DRAW_BEFORE_START';
  end if;
  select count(*) into v_shares from public.shares where committee_id = p_committee;
  if v_shares < 2 then raise exception 'At least 2 shares are needed' using hint = 'NOT_ENOUGH_SHARES'; end if;
  v_dates := public._draw_dates(c.cadence, c.cadence_value, c.first_draw_date, v_shares);
  insert into public.rounds (committee_id, number, scheduled_date, pot, status)
    select p_committee, i, v_dates[i],
           case when c.kisti_mode = 'daily' then c.draw_amount else c.installment * v_shares end, 'upcoming'
    from generate_series(1, v_shares) i;
  update public.committees set status = 'running', started_at = now() where id = p_committee;
  return v_shares;
end $$;
revoke execute on function public.start_committee(uuid, date) from public, anon;
grant execute on function public.start_committee(uuid, date) to authenticated, service_role;

-- =====================================================================
-- Task 2: record daily instalments by day and by range
-- =====================================================================

-- Per-row push only for per_draw rows; daily RPCs send one push per share themselves
-- (otherwise identical to 20261209000710).
create or replace function public._tg_payment_notify() returns trigger
language plpgsql security definer set search_path = '' as $$
declare c public.committees; s public.shares; r public.rounds; v_user uuid;
begin
  if new.for_date is not null then return null; end if;
  begin
    select * into c from public.committees where id = new.committee_id;
    select * into s from public.shares where id = new.share_id;
    select * into r from public.rounds where id = new.round_id;
    select user_id into v_user from public.committee_members where id = s.member_id and status = 'approved';
    perform public._notify_user(v_user, c.id, 'payment_recorded', jsonb_build_object(
      'committee_name', c.name, 'round_number', r.number, 'label', s.label, 'amount', new.amount, 'paid_on', new.paid_on));
    return null;
  exception when others then
    raise warning '_tg_payment_notify failed: %', sqlerrm;
  end;
  return null;
end $$;

-- Shared checks for the daily RPCs: manager, running, method, paid_on, daily mode, days inside
-- (round 1 period start .. last round scheduled_date). Returns the installment (per share per day).
create or replace function public._daily_guard(p_committee uuid, p_from date, p_to date, p_paid_on date, p_method text)
returns int
language plpgsql security definer set search_path = '' as $$
declare v_amount int; v_start date; v_end date;
begin
  v_amount := public._payment_guard(p_committee, p_paid_on, p_method);
  perform public._assert_kisti_mode(p_committee, 'daily');
  select p.from_day into v_start from public.rounds r, public._round_period(r.id) p
    where r.committee_id = p_committee order by r.number limit 1;
  select max(scheduled_date) into v_end from public.rounds where committee_id = p_committee;
  if p_from is null or p_to is null or p_from > p_to or p_from < v_start or p_to > v_end then
    raise exception 'Day is outside the committee' using hint = 'DAY_OUT_OF_RANGE';
  end if;
  return v_amount;
end $$;

-- One payment_recorded push per share that got new rows. p_rows: [{share_id, for_date, amount}].
create or replace function public._notify_daily(p_committee uuid, p_rows jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare v_name text; x record;
begin
  begin
    select name into v_name from public.committees where id = p_committee;
    for x in
      select s.label, m.user_id, sum(t.amount)::int amount, min(t.for_date) from_day, max(t.for_date) to_day, count(*)::int days
      from jsonb_to_recordset(coalesce(p_rows, '[]')) t(share_id uuid, for_date date, amount int)
      join public.shares s on s.id = t.share_id
      left join public.committee_members m on m.id = s.member_id and m.status = 'approved'
      group by s.id, s.label, m.user_id
    loop
      perform public._notify_user(x.user_id, p_committee, 'payment_recorded', jsonb_build_object(
        'committee_name', v_name, 'label', x.label, 'amount', x.amount,
        'from_day', x.from_day, 'to_day', x.to_day, 'days', x.days));
    end loop;
  exception when others then
    raise warning '_notify_daily failed: %', sqlerrm;
  end;
end $$;

-- One share, days p_from..p_to; days already paid are skipped. Returns how many rows were written.
create or replace function public.record_payment_days(p_share uuid, p_from date, p_to date, p_paid_on date, p_method text,
  p_txn text default null, p_note text default null) returns int
language plpgsql security definer set search_path = '' as $$
declare s public.shares; v_amount int; v_rows jsonb;
begin
  perform public._require_auth();
  select * into s from public.shares where id = p_share;
  if s.id is null then raise exception 'Share not found' using hint = 'NOT_MEMBER'; end if;
  v_amount := public._daily_guard(s.committee_id, p_from, p_to, p_paid_on, p_method);
  with ins as (
    insert into public.payments (committee_id, round_id, share_id, amount, paid_on, method, txn_id, note, recorded_by, for_date)
      select s.committee_id, public._round_for_day(s.committee_id, d::date), p_share, v_amount, p_paid_on, p_method,
             p_txn, p_note, auth.uid(), d::date
      from generate_series(p_from, p_to, interval '1 day') d
      on conflict (share_id, for_date) where for_date is not null do nothing
      returning share_id, for_date, amount)
  select jsonb_agg(to_jsonb(ins)) into v_rows from ins;
  perform public._notify_daily(s.committee_id, v_rows);
  return coalesce(jsonb_array_length(v_rows), 0);
end $$;

-- Many shares, one day; shares that already paid the day are skipped. Returns how many rows were written.
create or replace function public.record_day_bulk(p_committee uuid, p_day date, p_shares uuid[], p_paid_on date, p_method text)
returns int
language plpgsql security definer set search_path = '' as $$
declare v_amount int; v_rows jsonb;
begin
  perform public._require_auth();
  v_amount := public._daily_guard(p_committee, p_day, p_day, p_paid_on, p_method);
  if exists (select 1 from unnest(p_shares) u(id)
             where not exists (select 1 from public.shares s where s.id = u.id and s.committee_id = p_committee)) then
    raise exception 'Share is not in this committee' using hint = 'NOT_MEMBER';
  end if;
  with ins as (
    insert into public.payments (committee_id, round_id, share_id, amount, paid_on, method, recorded_by, for_date)
      select p_committee, public._round_for_day(p_committee, p_day), x, v_amount, p_paid_on, p_method, auth.uid(), p_day
      from (select distinct unnest(p_shares) x) d
      on conflict (share_id, for_date) where for_date is not null do nothing
      returning share_id, for_date, amount)
  select jsonb_agg(to_jsonb(ins)) into v_rows from ins;
  perform public._notify_daily(p_committee, v_rows);
  return coalesce(jsonb_array_length(v_rows), 0);
end $$;

revoke execute on function public._daily_guard(uuid, date, date, date, text),
  public._notify_daily(uuid, jsonb) from public, anon, authenticated;
revoke execute on function public.record_payment_days(uuid, date, date, date, text, text, text),
  public.record_day_bulk(uuid, date, uuid[], date, text) from public, anon;
grant execute on function public.record_payment_days(uuid, date, date, date, text, text, text),
  public.record_day_bulk(uuid, date, uuid[], date, text) to authenticated, service_role;
