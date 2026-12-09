-- Draw schedule (rounds) and starting a committee.
create type public.round_status as enum ('upcoming', 'drawn');

create table public.rounds (
  id uuid primary key default gen_random_uuid(),
  committee_id uuid not null references public.committees(id) on delete cascade,
  number int not null,
  scheduled_date date not null,
  status public.round_status not null default 'upcoming',
  winner_share_id uuid references public.shares(id) on delete set null,
  winner_member_id uuid references public.committee_members(id) on delete set null,
  pot int,
  drawn_at timestamptz,
  drawn_by uuid references auth.users(id) on delete set null,
  eligible_share_ids uuid[],
  cancel_count int not null default 0,
  payout_given_at date,
  payout_method text,
  unique (committee_id, number)
);

alter table public.rounds enable row level security;
create policy rounds_select on public.rounds for select to authenticated
  using (public.is_committee_member(committee_id));
grant select, insert, update, delete on public.rounds to authenticated, service_role;

-- p_n dates: element 0 is p_first itself; monthly_day clamps the day to the month's last day.
create or replace function public._draw_dates(p_cadence public.cadence_kind, p_value int, p_first date, p_n int)
returns date[]
language plpgsql immutable as $$
declare
  res date[] := '{}';
  m date;
begin
  for k in 0..p_n - 1 loop
    if k = 0 then
      res := res || p_first;
    elsif p_cadence = 'every_n_days' then
      res := res || (p_first + k * p_value);
    else
      m := (date_trunc('month', p_first) + make_interval(months => k))::date;
      res := res || (m + (least(p_value, extract(day from (m + interval '1 month - 1 day'))::int) - 1));
    end if;
  end loop;
  return res;
end $$;

create or replace function public.start_committee(p_committee uuid) returns int
language plpgsql security definer set search_path = '' as $$
declare
  c public.committees; v_shares int; v_dates date[];
begin
  perform public._assert_manager(p_committee);
  select * into c from public.committees where id = p_committee for update;
  if c.status <> 'setup' then raise exception 'Committee already started' using hint = 'COMMITTEE_NOT_SETUP'; end if;
  select count(*) into v_shares from public.shares where committee_id = p_committee;
  if v_shares < 2 then raise exception 'At least 2 shares are needed' using hint = 'NOT_ENOUGH_SHARES'; end if;
  v_dates := public._draw_dates(c.cadence, c.cadence_value, c.first_draw_date, v_shares);
  insert into public.rounds (committee_id, number, scheduled_date, pot, status)
    select p_committee, i, v_dates[i], c.installment * v_shares, 'upcoming'
    from generate_series(1, v_shares) i;
  update public.committees set status = 'running', started_at = now() where id = p_committee;
  return v_shares;
end $$;

create or replace function public.set_round_date(p_round uuid, p_date date) returns void
language plpgsql security definer set search_path = '' as $$
declare r public.rounds;
begin
  perform public._require_auth();
  select * into r from public.rounds where id = p_round;
  if not found then raise exception 'Round not found' using hint = 'NOT_MANAGER'; end if;
  perform public._assert_manager(r.committee_id);
  if r.status <> 'upcoming' then raise exception 'Round already drawn' using hint = 'ROUND_DRAWN'; end if;
  if p_date is null then raise exception 'Date is required' using hint = 'INVALID_DATE'; end if;
  update public.rounds set scheduled_date = p_date where id = p_round;
end $$;

revoke execute on function public.start_committee(uuid), public.set_round_date(uuid, date) from public, anon;
grant execute on function public.start_committee(uuid), public.set_round_date(uuid, date) to authenticated, service_role;
