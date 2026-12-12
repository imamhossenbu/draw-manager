-- Daily kisti: fixes from the whole-branch review. Idempotent.

-- ---------- preview_join_code: also kisti_mode and draw_amount (last columns) ----------
-- Return type changes, so drop and recreate (otherwise identical to 20261209001100_final_fixes).
drop function if exists public.preview_join_code(text);
create function public.preview_join_code(p_code text)
returns table(committee_id uuid, name text, manager_name text, installment int, status public.committee_status,
  kisti_mode text, draw_amount int)
language plpgsql security definer set search_path = '' as $$
begin
  perform public._require_auth();
  return query select c.id, c.name, p.full_name, c.installment, c.status, c.kisti_mode, c.draw_amount
    from public.committees c join public.profiles p on p.id = c.manager_id
    where c.join_code = upper(btrim(coalesce(p_code, '')))
      and c.status <> 'finished' and c.manager_id is not null;
  if not found then raise exception 'Invalid join code' using hint = 'INVALID_CODE'; end if;
end $$;
revoke execute on function public.preview_join_code(text) from public, anon;
grant execute on function public.preview_join_code(text) to authenticated, service_role;

-- ---------- round_paid_days: per share, distinct paid days in the round's period ----------
-- Lets the app count paid days without reading every payment row (PostgREST caps reads at 1000 rows).
-- Shares with no paid day are left out.
create or replace function public.round_paid_days(p_round uuid) returns table(share_id uuid, paid_days int)
language plpgsql security definer set search_path = '' as $$
declare r public.rounds; v_from date; v_to date;
begin
  perform public._require_auth();
  select * into r from public.rounds where id = p_round;
  if r.id is null or not public.is_committee_member(r.committee_id) then
    raise exception 'Not a member of this committee' using hint = 'NOT_MEMBER';
  end if;
  select p.from_day, p.to_day into v_from, v_to from public._round_period(p_round) p;
  return query select x.share_id, count(distinct x.for_date)::int
    from public.payments x
    where x.round_id = p_round and x.for_date between v_from and v_to
    group by x.share_id;
end $$;
revoke execute on function public.round_paid_days(uuid) from public, anon;
grant execute on function public.round_paid_days(uuid) to authenticated, service_role;
