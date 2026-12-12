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

-- =====================================================================
-- Task 3: eligibility, collected and carry, pot change, date change, reminders
-- =====================================================================

-- Unpaid days of a share for a round. daily: days of the period (up to p_until when given) with no
-- instalment; per_draw: 1 when the round has no payment of the share, else 0.
create or replace function public._unpaid_days(p_round uuid, p_share uuid, p_until date default null) returns int
language sql stable security definer set search_path = '' as $$
  select case when c.kisti_mode = 'daily' then
      (select count(*)::int
       from public._round_period(r.id) p,
            generate_series(p.from_day, least(p.to_day, coalesce(p_until, p.to_day)), interval '1 day') d
       where not exists (select 1 from public.payments x where x.share_id = p_share and x.for_date = d::date))
    else
      case when exists (select 1 from public.payments x where x.round_id = r.id and x.share_id = p_share) then 0 else 1 end
    end
  from public.rounds r join public.committees c on c.id = r.committee_id
  where r.id = p_round;
$$;
revoke execute on function public._unpaid_days(uuid, uuid, date) from public, anon, authenticated;

-- Daily: unpaid = any day of the period unpaid (otherwise identical to 20261209000500).
create or replace function public._eligible_shares(p_round uuid) returns uuid[]
language plpgsql stable security definer set search_path = '' as $$
declare r public.rounds; v_rule public.unpaid_rule; v uuid[];
begin
  select * into r from public.rounds where id = p_round;
  select unpaid_rule into v_rule from public.committees where id = r.committee_id;
  select coalesce(array_agg(s.id order by s.id), '{}') into v
  from public.shares s
  where s.committee_id = r.committee_id
    and not exists (select 1 from public.rounds w
                    where w.committee_id = r.committee_id and w.status = 'drawn' and w.winner_share_id = s.id)
    and (v_rule = 'warn' or public._unpaid_days(p_round, s.id) = 0);
  return v;
end $$;
revoke execute on function public._eligible_shares(uuid) from public, anon, authenticated;

-- New last column unpaid_days: daily = unpaid days of the period, per_draw = 0 or 1.
drop function if exists public.draw_preview(uuid);
create function public.draw_preview(p_round uuid)
returns table(share_id uuid, label text, eligible boolean, unpaid boolean, unpaid_days int)
language plpgsql security definer set search_path = '' as $$
declare v_c uuid; v_rule public.unpaid_rule;
begin
  perform public._require_auth();
  select committee_id into v_c from public.rounds where id = p_round;
  if v_c is null or not public.is_committee_member(v_c) then
    raise exception 'Not a member of this committee' using hint = 'NOT_MEMBER';
  end if;
  select unpaid_rule into v_rule from public.committees where id = v_c;
  return query
    select x.id, x.label, (v_rule = 'warn' or x.n = 0), x.n > 0, x.n
    from (select s.id, s.label, public._unpaid_days(p_round, s.id) as n
          from public.shares s
          where s.committee_id = v_c
            and not exists (select 1 from public.rounds w
                            where w.committee_id = v_c and w.status = 'drawn' and w.winner_share_id = s.id)) x
    order by x.label, x.id;
end $$;
revoke execute on function public.draw_preview(uuid) from public, anon;
grant execute on function public.draw_preview(uuid) to authenticated, service_role;

-- collected = this round's instalments + carry; carry (daily only) = max(0, earlier rounds' instalments - earlier pots).
create or replace function public.round_collected(p_round uuid) returns table(collected int, carry int, pot int)
language plpgsql security definer set search_path = '' as $$
declare r public.rounds; v_mode text; v_this int; v_paid bigint; v_pots bigint; v_carry int := 0;
begin
  perform public._require_auth();
  select * into r from public.rounds where id = p_round;
  if r.id is null or not public.is_committee_member(r.committee_id) then
    raise exception 'Not a member of this committee' using hint = 'NOT_MEMBER';
  end if;
  select kisti_mode into v_mode from public.committees where id = r.committee_id;
  select coalesce(sum(x.amount), 0)::int into v_this from public.payments x where x.round_id = p_round;
  if v_mode = 'daily' then
    select coalesce(sum(x.amount), 0) into v_paid
      from public.payments x join public.rounds w on w.id = x.round_id
      where w.committee_id = r.committee_id and w.number < r.number;
    select coalesce(sum(w.pot), 0) into v_pots
      from public.rounds w where w.committee_id = r.committee_id and w.number < r.number;
    v_carry := greatest(0, v_paid - v_pots)::int;
  end if;
  return query select v_this + v_carry, v_carry, r.pot;
end $$;
revoke execute on function public.round_collected(uuid) from public, anon;
grant execute on function public.round_collected(uuid) to authenticated, service_role;

-- Daily only: change an upcoming round's pot; the round trigger sends pot_changed.
create or replace function public.set_round_pot(p_round uuid, p_amount int) returns void
language plpgsql security definer set search_path = '' as $$
declare r public.rounds;
begin
  perform public._require_auth();
  select * into r from public.rounds where id = p_round for update;
  if not found then raise exception 'Round not found' using hint = 'NOT_MANAGER'; end if;
  perform public._assert_manager(r.committee_id);
  perform public._assert_kisti_mode(r.committee_id, 'daily');
  if r.status <> 'upcoming' then raise exception 'Round already drawn' using hint = 'ROUND_DRAWN'; end if;
  if p_amount is null or p_amount <= 0 then raise exception 'Amount must be positive' using hint = 'INVALID_AMOUNT'; end if;
  update public.rounds set pot = p_amount where id = p_round;
end $$;
revoke execute on function public.set_round_pot(uuid, int) from public, anon;
grant execute on function public.set_round_pot(uuid, int) to authenticated, service_role;

-- pot_changed on an upcoming round's pot change (otherwise identical to 20261209000710).
create or replace function public._tg_round_notify() returns trigger
language plpgsql security definer set search_path = '' as $$
declare c public.committees; v_label text; v_user uuid; x record;
begin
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
    if old.status = 'upcoming' and new.status = 'upcoming' and old.pot is distinct from new.pot then
      perform public._notify_committee(c.id, 'pot_changed', jsonb_build_object(
        'committee_name', c.name, 'round_number', new.number, 'pot', new.pot));
    end if;
    if old.payout_given_at is null and new.payout_given_at is not null then
      select label into v_label from public.shares where id = new.winner_share_id;
      select user_id into v_user from public.committee_members where id = new.winner_member_id and status = 'approved';
      perform public._notify_user(v_user, c.id, 'payout_given', jsonb_build_object(
        'committee_name', c.name, 'round_number', new.number, 'label', v_label, 'pot', new.pot,
        'method', new.payout_method));
    end if;
    return null;
  exception when others then
    raise warning '_tg_round_notify failed: %', sqlerrm;
  end;
  return null;
end $$;

-- A daily row's round_id follows its for_date: re-assigning it is not an edit (no log row, no updated_at).
create or replace function public._payments_log() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'DELETE' then
    insert into public.payment_log (committee_id, round_id, share_id, actor_id, action, amount, paid_on, method, for_date)
    values (old.committee_id, old.round_id, old.share_id, auth.uid(), 'delete', old.amount, old.paid_on, old.method, old.for_date);
    return old;
  elsif tg_op = 'UPDATE' then
    if (old.amount, old.paid_on, old.method, case when old.for_date is null then old.round_id end, old.share_id, old.txn_id,
        old.note, old.for_date)
       is not distinct from (new.amount, new.paid_on, new.method, case when new.for_date is null then new.round_id end,
        new.share_id, new.txn_id, new.note, new.for_date) then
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

drop trigger if exists payments_updated_at on public.payments;
create trigger payments_updated_at before update on public.payments
  for each row
  when ((old.amount, old.paid_on, old.method, case when old.for_date is null then old.round_id end, old.share_id, old.txn_id,
         old.note, old.for_date)
        is distinct from (new.amount, new.paid_on, new.method, case when new.for_date is null then new.round_id end,
         new.share_id, new.txn_id, new.note, new.for_date))
  execute function public.set_updated_at();

-- Daily: today or later, strictly between the neighbour draws, and (last round) not before a paid day;
-- then this round's and the next round's instalments are re-assigned by for_date. per_draw as 20261209000300.
create or replace function public.set_round_date(p_round uuid, p_date date) returns void
language plpgsql security definer set search_path = '' as $$
declare r public.rounds; v_mode text; v_prev date; v_next public.rounds;
begin
  perform public._require_auth();
  select * into r from public.rounds where id = p_round for update;
  if not found then raise exception 'Round not found' using hint = 'NOT_MANAGER'; end if;
  perform public._assert_manager(r.committee_id);
  if r.status <> 'upcoming' then raise exception 'Round already drawn' using hint = 'ROUND_DRAWN'; end if;
  if p_date is null then raise exception 'Date is required' using hint = 'INVALID_DATE'; end if;
  select kisti_mode into v_mode from public.committees where id = r.committee_id;
  if v_mode = 'daily' then
    -- serialise with draw/cancel of this committee, as draw_round does (20261209000510): 'no key update'
    -- so it does not conflict with the KEY SHARE lock a concurrent payment insert takes via its FK
    perform 1 from public.committees where id = r.committee_id for no key update;
    select scheduled_date into v_prev from public.rounds
      where committee_id = r.committee_id and number < r.number order by number desc limit 1;
    select * into v_next from public.rounds
      where committee_id = r.committee_id and number > r.number order by number limit 1;
    if p_date < public._dhaka_today() or p_date <= v_prev or p_date >= v_next.scheduled_date
       or (v_next.id is null and exists (select 1 from public.payments
             where committee_id = r.committee_id and for_date > p_date)) then
      raise exception 'Draw date is out of order' using hint = 'DATE_OUT_OF_ORDER';
    end if;
  end if;
  update public.rounds set scheduled_date = p_date where id = p_round;
  if v_mode = 'daily' then
    update public.payments x set round_id = public._round_for_day(r.committee_id, x.for_date)
    where x.committee_id = r.committee_id and x.for_date is not null
      and x.round_id in (r.id, v_next.id)
      and x.round_id is distinct from public._round_for_day(r.committee_id, x.for_date);
  end if;
end $$;

-- Daily committees: reminder_due only the day before and on the draw day, for shares with unpaid days
-- up to p_today, with 'days'. per_draw part and draw_today as 20261209000700.
create or replace function public._send_reminders(p_today date) returns void
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.notifications (user_id, committee_id, kind, data)
  select distinct m.user_id, c.id, 'reminder_due', jsonb_build_object(
    'committee_name', c.name, 'round_number', r.number, 'label', s.label,
    'amount', c.installment, 'scheduled_date', r.scheduled_date)
  from public.rounds r
  join public.committees c on c.id = r.committee_id and c.status = 'running' and not c.is_blocked and c.kisti_mode = 'per_draw'
  join public.shares s on s.committee_id = c.id
  join public.committee_members m on m.id = s.member_id and m.status = 'approved' and m.user_id is not null
  where r.status = 'upcoming' and r.scheduled_date in (p_today, p_today + 2)
    and not exists (select 1 from public.payments p where p.round_id = r.id and p.share_id = s.id)
    and not exists (select 1 from public.rounds w where w.committee_id = c.id and w.status = 'drawn' and w.winner_share_id = s.id);

  insert into public.notifications (user_id, committee_id, kind, data)
  select m.user_id, c.id, 'reminder_due', jsonb_build_object(
    'committee_name', c.name, 'round_number', r.number, 'label', s.label,
    'amount', c.installment, 'scheduled_date', r.scheduled_date, 'days', u.days)
  from public.rounds r
  join public.committees c on c.id = r.committee_id and c.status = 'running' and not c.is_blocked and c.kisti_mode = 'daily'
  join public.shares s on s.committee_id = c.id
  join public.committee_members m on m.id = s.member_id and m.status = 'approved' and m.user_id is not null
  cross join lateral (select public._unpaid_days(r.id, s.id, p_today) as days) u
  where r.status = 'upcoming' and r.scheduled_date in (p_today, p_today + 1) and u.days > 0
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
