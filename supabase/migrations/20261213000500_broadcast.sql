-- Super admin panel, task 4: broadcasts as notifications.

-- ---------- notifications: broadcast kind ----------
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
  'reminder_due','draw_today','manager_changed','pot_changed','broadcast'));

-- ---------- recipients (shared by the count and the send) ----------
create or replace function public._broadcast_recipients(p_target text, p_committee_ids uuid[]) returns setof uuid
language plpgsql stable security definer set search_path = '' as $$
begin
  if p_target = 'all' then
    return query select p.id from public.profiles p where not p.is_blocked;
  elsif p_target = 'managers' then
    return query select distinct c.manager_id from public.committees c
      join public.profiles p on p.id = c.manager_id
      where c.status in ('setup', 'running') and not p.is_blocked;
  elsif p_target = 'committees' and coalesce(cardinality(p_committee_ids), 0) > 0 then
    return query select distinct m.user_id from public.committee_members m
      join public.profiles p on p.id = m.user_id
      where m.committee_id = any (p_committee_ids) and m.status = 'approved' and not p.is_blocked;
  else
    raise exception 'অবৈধ প্রাপক' using hint = 'BAD_TARGET';
  end if;
end $$;
revoke execute on function public._broadcast_recipients(text, uuid[]) from public, anon, authenticated;

-- ---------- admin_broadcast_audience ----------
create or replace function public.admin_broadcast_audience(p_target text, p_committee_ids uuid[]) returns int
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public._require_permission('broadcast');
  return (select count(*) from public._broadcast_recipients(p_target, p_committee_ids))::int;
end $$;
revoke execute on function public.admin_broadcast_audience(text, uuid[]) from public, anon;
grant execute on function public.admin_broadcast_audience(text, uuid[]) to authenticated, service_role;

-- ---------- admin_pick_committees ----------
create or replace function public.admin_pick_committees(p_q text) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_q text := nullif(trim(coalesce(p_q, '')), '');
begin
  perform public._require_permission('broadcast');
  return coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name, 'join_code', x.join_code)
                     order by x.created_at desc, x.id)
    from (select c.id, c.name, c.join_code, c.created_at from public.committees c
          where v_q is null
             or c.name ilike '%' || public._like_escape(v_q) || '%'
             or c.join_code like upper(public._like_escape(v_q)) || '%'
          order by c.created_at desc, c.id limit 20) x), '[]'::jsonb);
end $$;
revoke execute on function public.admin_pick_committees(text) from public, anon;
grant execute on function public.admin_pick_committees(text) to authenticated, service_role;

-- ---------- admin_send_broadcast ----------
create or replace function public.admin_send_broadcast(p_title text, p_body text, p_target text, p_committee_ids uuid[]) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_admin uuid;
  v_ids uuid[] := case when p_target = 'committees' then coalesce(p_committee_ids, '{}') else '{}' end;
  v_id uuid := gen_random_uuid();
  v_count int;
begin
  perform public._require_permission('broadcast');
  v_admin := (select auth.uid());
  select count(*) into v_count from public._broadcast_recipients(p_target, p_committee_ids);
  if v_count = 0 then
    raise exception 'কোনো প্রাপক নেই' using hint = 'NO_AUDIENCE';
  end if;
  insert into public.broadcasts (id, title, body, target, committee_ids, sent_at, sent_count, created_by)
  values (v_id, trim(p_title), p_body, p_target, v_ids, now(), v_count, v_admin);
  insert into public.notifications (user_id, committee_id, kind, data)
  select r, null, 'broadcast', jsonb_build_object('title', trim(p_title), 'body', p_body, 'broadcast_id', v_id)
  from public._broadcast_recipients(p_target, p_committee_ids) r;
  perform public._audit('broadcast.send', 'broadcast', v_id::text, jsonb_build_object('target', p_target, 'count', v_count));
  return jsonb_build_object('id', v_id, 'sent_count', v_count);
end $$;
revoke execute on function public.admin_send_broadcast(text, text, text, uuid[]) from public, anon;
grant execute on function public.admin_send_broadcast(text, text, text, uuid[]) to authenticated, service_role;

-- ---------- admin_list_broadcasts ----------
create or replace function public.admin_list_broadcasts(p_limit int default 25, p_offset int default 0) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_limit int := least(greatest(coalesce(p_limit, 25), 1), 100);
  v_offset int := greatest(coalesce(p_offset, 0), 0);
begin
  perform public._require_permission('broadcast');
  return jsonb_build_object(
    'rows', coalesce((select jsonb_agg(to_jsonb(x) order by x.sent_at desc, x.id desc) from (
        select b.id, b.title, b.body, b.target, cardinality(b.committee_ids) as committee_count, b.sent_count,
               p.full_name as created_by_name, b.sent_at
        from public.broadcasts b left join public.profiles p on p.id = b.created_by
        order by b.sent_at desc, b.id desc limit v_limit offset v_offset) x), '[]'::jsonb),
    'total', (select count(*) from public.broadcasts));
end $$;
revoke execute on function public.admin_list_broadcasts(int, int) from public, anon;
grant execute on function public.admin_list_broadcasts(int, int) to authenticated, service_role;

-- ---------- mark_all_notifications_read ----------
create or replace function public.mark_all_notifications_read() returns void
language plpgsql security definer set search_path = '' as $$
declare u uuid := public._require_auth();
begin
  update public.notifications set read_at = now() where user_id = u and read_at is null;
end $$;
revoke execute on function public.mark_all_notifications_read() from public, anon;
grant execute on function public.mark_all_notifications_read() to authenticated, service_role;
