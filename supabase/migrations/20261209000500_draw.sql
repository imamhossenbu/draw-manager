-- Server-side fair draw, one-time cancel (within 24h) and payout marking.
create table public.cancelled_draws (
  id uuid primary key default gen_random_uuid(),
  committee_id uuid not null references public.committees(id) on delete cascade,
  round_id uuid not null references public.rounds(id) on delete cascade,
  winner_share_id uuid references public.shares(id) on delete set null,
  winner_member_id uuid references public.committee_members(id) on delete set null,
  drawn_at timestamptz,
  cancelled_at timestamptz not null default now(),
  cancelled_by uuid references auth.users(id) on delete set null,
  reason text not null,
  eligible_share_ids uuid[]
);
create index cancelled_draws_round_idx on public.cancelled_draws (round_id);
create index cancelled_draws_committee_idx on public.cancelled_draws (committee_id);

alter table public.cancelled_draws enable row level security;
create policy cancelled_draws_select on public.cancelled_draws for select to authenticated
  using (public.is_committee_member(committee_id));
grant select, insert, update, delete on public.cancelled_draws to authenticated, service_role;

-- Shares that may win this round: not already the winner of a drawn round of the
-- committee, and (under 'exclude') with a payment recorded for this round.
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
    and (v_rule = 'warn'
         or exists (select 1 from public.payments p where p.round_id = p_round and p.share_id = s.id));
  return v;
end $$;

create or replace function public.draw_round(p_round uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  r public.rounds; c public.committees;
  v_eligible uuid[]; n bigint; v_rand bigint; v_winner uuid; v_member uuid;
begin
  perform public._require_auth();
  select * into r from public.rounds where id = p_round for update;
  if not found then raise exception 'Round not found' using hint = 'NOT_MANAGER'; end if;
  perform public._assert_manager(r.committee_id);
  -- serialise every draw/cancel of this committee
  select * into c from public.committees where id = r.committee_id for update;
  if c.status <> 'running' then raise exception 'Committee is not running' using hint = 'COMMITTEE_NOT_RUNNING'; end if;
  if r.status = 'drawn' then raise exception 'Round already drawn' using hint = 'ROUND_DRAWN'; end if;
  if exists (select 1 from public.rounds where committee_id = r.committee_id and number < r.number and status = 'upcoming') then
    raise exception 'An earlier round has not been drawn' using hint = 'ROUND_NOT_NEXT';
  end if;
  if r.scheduled_date > (now() at time zone 'Asia/Dhaka')::date then
    raise exception 'Draw date has not come yet' using hint = 'TOO_EARLY';
  end if;
  v_eligible := public._eligible_shares(p_round);
  n := coalesce(array_length(v_eligible, 1), 0);
  if n = 0 then raise exception 'No eligible share for this draw' using hint = 'NO_ELIGIBLE'; end if;

  -- unbiased index: rejection sampling over 32 random bits
  loop
    v_rand := ('x' || encode(extensions.gen_random_bytes(4), 'hex'))::bit(32)::bigint;
    exit when v_rand < (4294967296 / n) * n;
  end loop;
  v_winner := v_eligible[(v_rand % n) + 1];
  select member_id into v_member from public.shares where id = v_winner;

  update public.rounds set status = 'drawn', winner_share_id = v_winner, winner_member_id = v_member,
    drawn_at = now(), drawn_by = auth.uid(), eligible_share_ids = v_eligible
  where id = p_round;
  if not exists (select 1 from public.rounds where committee_id = r.committee_id and status = 'upcoming') then
    update public.committees set status = 'finished' where id = r.committee_id;
  end if;
  return v_winner;
end $$;

create or replace function public.cancel_draw(p_round uuid, p_reason text) returns void
language plpgsql security definer set search_path = '' as $$
declare r public.rounds; v_reason text := trim(coalesce(p_reason, ''));
begin
  perform public._require_auth();
  select * into r from public.rounds where id = p_round for update;
  if not found then raise exception 'Round not found' using hint = 'NOT_MANAGER'; end if;
  perform public._assert_manager(r.committee_id);
  perform 1 from public.committees where id = r.committee_id for update;
  if v_reason = '' then raise exception 'A reason is required' using hint = 'REASON_REQUIRED'; end if;
  if r.status <> 'drawn' or exists (select 1 from public.rounds
       where committee_id = r.committee_id and status = 'drawn' and number > r.number) then
    raise exception 'Only the latest draw can be cancelled' using hint = 'NOT_LATEST_DRAW';
  end if;
  if r.cancel_count >= 1 then raise exception 'This draw was already cancelled once' using hint = 'ALREADY_CANCELLED'; end if;
  if r.drawn_at <= now() - interval '24 hours' then
    raise exception 'Cancel window (24 hours) has passed' using hint = 'CANCEL_WINDOW_PASSED';
  end if;

  insert into public.cancelled_draws (committee_id, round_id, winner_share_id, winner_member_id, drawn_at,
    cancelled_by, reason, eligible_share_ids)
  values (r.committee_id, p_round, r.winner_share_id, r.winner_member_id, r.drawn_at,
    auth.uid(), v_reason, r.eligible_share_ids);
  update public.rounds set status = 'upcoming', winner_share_id = null, winner_member_id = null,
    eligible_share_ids = null, drawn_at = null, drawn_by = null, payout_given_at = null, payout_method = null,
    cancel_count = 1
  where id = p_round;
  update public.committees set status = 'running' where id = r.committee_id and status = 'finished';
end $$;

create or replace function public.mark_payout(p_round uuid, p_method text, p_on date) returns void
language plpgsql security definer set search_path = '' as $$
declare r public.rounds;
begin
  perform public._require_auth();
  select * into r from public.rounds where id = p_round for update;
  if not found then raise exception 'Round not found' using hint = 'NOT_MANAGER'; end if;
  perform public._assert_manager(r.committee_id);
  if r.status <> 'drawn' then raise exception 'Round has not been drawn' using hint = 'NOT_DRAWN'; end if;
  if p_method is null or p_method not in ('cash','bkash','nagad','rocket','bank','other') then
    raise exception 'Invalid payment method' using hint = 'INVALID_METHOD';
  end if;
  if p_on is null then raise exception 'Date is required' using hint = 'INVALID_DATE'; end if;
  update public.rounds set payout_method = p_method, payout_given_at = p_on where id = p_round;
end $$;

-- For the wheel and the unpaid warning; any approved member may call it.
create or replace function public.draw_preview(p_round uuid)
returns table(share_id uuid, label text, eligible boolean, unpaid boolean)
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
    select x.id, x.label, (v_rule = 'warn' or not x.unpaid), x.unpaid
    from (select s.id, s.label,
                 not exists (select 1 from public.payments p where p.round_id = p_round and p.share_id = s.id) as unpaid
          from public.shares s
          where s.committee_id = v_c
            and not exists (select 1 from public.rounds w
                            where w.committee_id = v_c and w.status = 'drawn' and w.winner_share_id = s.id)) x
    order by x.label, x.id;
end $$;

revoke execute on function public._eligible_shares(uuid) from public, anon, authenticated;
revoke execute on function public.draw_round(uuid), public.cancel_draw(uuid, text),
  public.mark_payout(uuid, text, date), public.draw_preview(uuid) from public, anon;
grant execute on function public.draw_round(uuid), public.cancel_draw(uuid, text),
  public.mark_payout(uuid, text, date), public.draw_preview(uuid) to authenticated, service_role;
