-- Final whole-branch review fixes.

-- ---------- I-1: reset rule excludes admins and blocked committees ----------
create or replace function public.can_manager_reset_password(p_committee uuid, p_user uuid) returns boolean
language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null or p_user is null or p_user = auth.uid() then return false; end if;
  if not public.is_committee_manager(p_committee) then return false; end if;
  if exists (select 1 from public.committees where id = p_committee and is_blocked) then return false; end if;
  if exists (select 1 from public.admins where user_id = p_user) then return false; end if;
  if not exists (select 1 from public.committee_members
    where committee_id = p_committee and user_id = p_user and status = 'approved') then return false; end if;
  if exists (select 1 from public.committee_members m join public.committees c on c.id = m.committee_id
    where m.user_id = p_user and m.status in ('pending', 'approved') and c.manager_id is distinct from auth.uid()) then
    return false;
  end if;
  return exists (select 1 from public.profiles where id = p_user and not email_verified);
end $$;

-- ---------- I-2: one push per chunk of 500 ids ----------
create or replace function public._on_notifications_push() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_ids uuid[]; i int;
begin
  begin
    select array_agg(id) into v_ids from new_rows;
    if v_ids is not null then
      for i in 0 .. (cardinality(v_ids) - 1) / 500 loop
        perform public._push(jsonb_build_object('kind', 'notifications',
          'ids', to_jsonb(v_ids[i * 500 + 1 : i * 500 + 500])));
      end loop;
    end if;
  exception when others then
    raise warning '_on_notifications_push failed: %', sqlerrm;
  end;
  return null;
end $$;

-- ---------- I-4: no-op payment updates (FK set null on purge) are not logged ----------
create or replace function public._payments_log() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'DELETE' then
    insert into public.payment_log (committee_id, round_id, share_id, actor_id, action, amount, paid_on, method)
    values (old.committee_id, old.round_id, old.share_id, auth.uid(), 'delete', old.amount, old.paid_on, old.method);
    return old;
  elsif tg_op = 'UPDATE' then
    if (old.amount, old.paid_on, old.method, old.round_id, old.share_id, old.txn_id, old.note)
       is not distinct from (new.amount, new.paid_on, new.method, new.round_id, new.share_id, new.txn_id, new.note) then
      return new;
    end if;
    insert into public.payment_log (committee_id, round_id, share_id, actor_id, action, amount, paid_on, old_paid_on, method)
    values (new.committee_id, new.round_id, new.share_id, auth.uid(), 'update', new.amount, new.paid_on, old.paid_on, new.method);
    return new;
  end if;
  insert into public.payment_log (committee_id, round_id, share_id, actor_id, action, amount, paid_on, method)
  values (new.committee_id, new.round_id, new.share_id, auth.uid(), 'insert', new.amount, new.paid_on, new.method);
  return new;
end $$;

drop trigger payments_updated_at on public.payments;
create trigger payments_updated_at before update on public.payments
  for each row
  when ((old.amount, old.paid_on, old.method, old.round_id, old.share_id, old.txn_id, old.note)
        is distinct from (new.amount, new.paid_on, new.method, new.round_id, new.share_id, new.txn_id, new.note))
  execute function public.set_updated_at();

-- ---------- M2: lock the round before the ROUND_DRAWN check ----------
create or replace function public.update_payment(p_payment uuid, p_paid_on date, p_method text, p_txn text, p_note text) returns void
language plpgsql security definer set search_path = '' as $$
declare p public.payments; rs public.round_status;
begin
  perform public._require_auth();
  select * into p from public.payments where id = p_payment;
  if not found then raise exception 'Payment not found' using hint = 'NOT_MANAGER'; end if;
  perform public._payment_guard(p.committee_id, p_paid_on, p_method);
  select status into rs from public.rounds where id = p.round_id for share;
  if rs = 'drawn' then raise exception 'Round already drawn' using hint = 'ROUND_DRAWN'; end if;
  update public.payments set paid_on = p_paid_on, method = p_method, txn_id = p_txn, note = p_note where id = p_payment;
end $$;

create or replace function public.delete_payment(p_payment uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare p public.payments; rs public.round_status;
begin
  perform public._require_auth();
  select * into p from public.payments where id = p_payment;
  if not found then raise exception 'Payment not found' using hint = 'NOT_MANAGER'; end if;
  perform public._assert_manager(p.committee_id);
  if (select status from public.committees where id = p.committee_id) = 'setup' then
    raise exception 'Committee has not started' using hint = 'COMMITTEE_NOT_RUNNING';
  end if;
  select status into rs from public.rounds where id = p.round_id for share;
  if rs = 'drawn' then raise exception 'Round already drawn' using hint = 'ROUND_DRAWN'; end if;
  delete from public.payments where id = p_payment;
end $$;

-- ---------- I-5: remove_member ----------
create or replace function public.remove_member(p_member_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare m public.committee_members; v_status public.committee_status;
begin
  perform public._require_auth();
  select * into m from public.committee_members where id = p_member_id and status = 'approved';
  if not found then raise exception 'সদস্য পাওয়া যায়নি' using hint = 'NOT_MEMBER'; end if;
  perform public._assert_manager(m.committee_id);
  if m.role = 'manager' or m.user_id = auth.uid() then
    raise exception 'ম্যানেজার নিজেকে সরাতে পারবেন না' using hint = 'SOLE_MANAGER';
  end if;
  select status into v_status from public.committees where id = m.committee_id;
  if v_status = 'setup' then
    delete from public.share_transfers where from_member = m.id or to_member = m.id;
    delete from public.committee_members where id = m.id;  -- shares cascade
  else
    if exists (select 1 from public.shares where member_id = m.id) then
      raise exception 'এই সদস্যের শেয়ার আছে, আগে শেয়ার হস্তান্তর করুন' using hint = 'MEMBER_HAS_SHARES';
    end if;
    update public.committee_members set status = 'removed' where id = m.id;
  end if;
end $$;
revoke execute on function public.remove_member(uuid) from public, anon;
grant execute on function public.remove_member(uuid) to authenticated, service_role;

-- ---------- M1: offline-link approval notifies the user ----------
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
    elsif tg_op = 'UPDATE' and new.status = 'approved' and (old.status = 'pending' or old.user_id is null) then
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
drop trigger committee_members_notify_upd on public.committee_members;
create trigger committee_members_notify_upd after update of status, user_id on public.committee_members
  for each row execute function public._tg_member_notify();

-- ---------- M5: finished / manager-less committees cannot be joined ----------
create or replace function public.preview_join_code(p_code text)
returns table(committee_id uuid, name text, manager_name text, installment int, status public.committee_status)
language plpgsql security definer set search_path = '' as $$
begin
  perform public._require_auth();
  return query select c.id, c.name, p.full_name, c.installment, c.status
    from public.committees c join public.profiles p on p.id = c.manager_id
    where c.join_code = upper(btrim(coalesce(p_code, '')))
      and c.status <> 'finished' and c.manager_id is not null;
  if not found then raise exception 'Invalid join code' using hint = 'INVALID_CODE'; end if;
end $$;

create or replace function public.request_join(p_code text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare u uuid := public._require_auth(); c public.committees; m public.committee_members; p public.profiles;
begin
  select * into c from public.committees where join_code = upper(btrim(coalesce(p_code, '')));
  if not found or c.status = 'finished' or c.manager_id is null then
    raise exception 'Invalid join code' using hint = 'INVALID_CODE';
  end if;
  if c.is_blocked then raise exception 'This committee is blocked' using hint = 'COMMITTEE_BLOCKED'; end if;
  select * into m from public.committee_members where committee_id = c.id and user_id = u;
  if found then
    if m.status in ('pending', 'approved') then
      raise exception 'Already a member or pending' using hint = 'ALREADY_MEMBER';
    end if;
    update public.committee_members set status = 'pending', requested_at = now(), approved_at = null where id = m.id;
    return m.id;
  end if;
  select * into p from public.profiles where id = u;
  insert into public.committee_members (committee_id, user_id, display_name, phone, role, status)
    values (c.id, u, p.full_name, p.phone, 'member', 'pending') returning id into m.id;
  return m.id;
end $$;

-- ---------- M7: unpaid_rule is frozen once the committee has started ----------
create or replace function public.update_committee(p_committee uuid, p_name text, p_unpaid_rule public.unpaid_rule) returns void
language plpgsql security definer set search_path = '' as $$
declare v_name text := nullif(btrim(coalesce(p_name, '')), ''); c public.committees;
begin
  perform public._assert_manager(p_committee);
  if v_name is null then raise exception 'Committee name is required' using hint = 'INVALID_NAME'; end if;
  select * into c from public.committees where id = p_committee;
  if c.status <> 'setup' and p_unpaid_rule is not null and p_unpaid_rule is distinct from c.unpaid_rule then
    raise exception 'Committee already running' using hint = 'COMMITTEE_RUNNING';
  end if;
  update public.committees set name = v_name, unpaid_rule = coalesce(p_unpaid_rule, unpaid_rule) where id = p_committee;
end $$;

-- ---------- M11: draw_cancelled carries the cancelled winner's label ----------
create or replace function public._tg_cancel_notify() returns trigger
language plpgsql security definer set search_path = '' as $$
declare c public.committees; r public.rounds; v_label text;
begin
  begin
    select * into c from public.committees where id = new.committee_id;
    select * into r from public.rounds where id = new.round_id;
    select label into v_label from public.shares where id = new.winner_share_id;
    perform public._notify_committee(c.id, 'draw_cancelled', jsonb_build_object(
      'committee_name', c.name, 'round_number', r.number, 'reason', new.reason, 'label', v_label));
    return null;
  exception when others then
    raise warning '_tg_cancel_notify failed: %', sqlerrm;
  end;
  return null;
end $$;

-- ---------- M15: new functions are not executable by default ----------
alter default privileges in schema public revoke execute on functions from public, anon, authenticated;
alter default privileges for role postgres in schema public revoke execute on functions from public, anon, authenticated;
