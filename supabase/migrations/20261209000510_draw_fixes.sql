-- Fixes for 20261209000500_draw:
-- 1. committee lock is FOR NO KEY UPDATE (a payment insert holds KEY SHARE on the
--    committee via its FK and then waits on the round -> deadlock with FOR UPDATE).
-- 2. a redraw after cancel must keep every share that was eligible in the cancelled draw (POOL_SHRUNK).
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
  -- serialise every draw/cancel of this committee; 'no key update' so it does not
  -- conflict with the KEY SHARE lock a concurrent payment insert takes via its FK
  select * into c from public.committees where id = r.committee_id for no key update;
  if c.status <> 'running' then raise exception 'Committee is not running' using hint = 'COMMITTEE_NOT_RUNNING'; end if;
  if r.status = 'drawn' then raise exception 'Round already drawn' using hint = 'ROUND_DRAWN'; end if;
  if exists (select 1 from public.rounds where committee_id = r.committee_id and number < r.number and status = 'upcoming') then
    raise exception 'An earlier round has not been drawn' using hint = 'ROUND_NOT_NEXT';
  end if;
  if r.scheduled_date > (now() at time zone 'Asia/Dhaka')::date then
    raise exception 'Draw date has not come yet' using hint = 'TOO_EARLY';
  end if;
  v_eligible := public._eligible_shares(p_round);
  -- after a cancel the redraw pool may not shrink (no deleting payments to steer the result)
  if r.cancel_count >= 1 and exists (
       select 1 from public.cancelled_draws cd, unnest(cd.eligible_share_ids) e(id)
       where cd.round_id = p_round and not (e.id = any(v_eligible))) then
    raise exception 'Eligible pool is smaller than in the cancelled draw' using hint = 'POOL_SHRUNK';
  end if;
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
  perform 1 from public.committees where id = r.committee_id for no key update;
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
