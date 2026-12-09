-- Notification triggers must never block the operation that caused them.
create or replace function public._tg_member_notify() returns trigger
language plpgsql security definer set search_path = '' as $$
declare c public.committees;
begin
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
  exception when others then
    raise warning '_tg_member_notify failed: %', sqlerrm;
  end;
  return null;
end $$;

create or replace function public._tg_payment_notify() returns trigger
language plpgsql security definer set search_path = '' as $$
declare c public.committees; s public.shares; r public.rounds; v_user uuid;
begin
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

create or replace function public._tg_cancel_notify() returns trigger
language plpgsql security definer set search_path = '' as $$
declare c public.committees; r public.rounds;
begin
  begin
    select * into c from public.committees where id = new.committee_id;
    select * into r from public.rounds where id = new.round_id;
    perform public._notify_committee(c.id, 'draw_cancelled', jsonb_build_object(
      'committee_name', c.name, 'round_number', r.number, 'reason', new.reason));
    return null;
  exception when others then
    raise warning '_tg_cancel_notify failed: %', sqlerrm;
  end;
  return null;
end $$;

create or replace function public._tg_manager_notify() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_name text;
begin
  begin
    select display_name into v_name from public.committee_members
      where committee_id = new.id and user_id = new.manager_id limit 1;
    perform public._notify_committee(new.id, 'manager_changed', jsonb_build_object(
      'committee_name', new.name, 'manager_name', v_name));
    return null;
  exception when others then
    raise warning '_tg_manager_notify failed: %', sqlerrm;
  end;
  return null;
end $$;

