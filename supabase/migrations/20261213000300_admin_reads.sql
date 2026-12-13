-- Super admin panel, task 2: read RPCs for the dashboard, committees and users.
-- Every RPC is security definer, checks the permission first, and is callable only by signed-in users.

-- ---------- helpers ----------
-- LIKE-escape a search term so that % and _ are plain characters.
create or replace function public._like_escape(p text) returns text
language sql immutable set search_path = '' as $$
  select replace(replace(replace(coalesce(p, ''), '\', '\\'), '%', '\%'), '_', '\_')
$$;
revoke execute on function public._like_escape(text) from public, anon, authenticated;

-- The normalized phone for a search term, or null when the term is not a phone number.
-- A bare 10-digit number without the leading 0 (1712345678) counts as a phone too.
create or replace function public._search_phone(p text) returns text
language plpgsql immutable set search_path = '' as $$
declare d text;
begin
  begin
    return public.normalize_phone(p);
  exception when others then
    d := regexp_replace(translate(coalesce(p, ''), '০১২৩৪৫৬৭৮৯', '0123456789'), '[^0-9]', '', 'g');
    if d ~ '^1[3-9][0-9]{8}$' then
      begin
        return public.normalize_phone('0' || d);
      exception when others then
        return null;
      end;
    end if;
    return null;
  end;
end $$;
revoke execute on function public._search_phone(text) from public, anon, authenticated;

-- ---------- admin_dashboard ----------
create or replace function public.admin_dashboard() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_today date := (now() at time zone 'Asia/Dhaka')::date;
begin
  perform public._require_auth();
  if not public.is_admin() then
    raise exception 'শুধু অ্যাডমিন করতে পারবেন' using hint = 'NOT_ADMIN';
  end if;
  return jsonb_build_object(
    'committees_total', (select count(*) from public.committees),
    'users_total', (select count(*) from public.profiles),
    'committees_running', (select count(*) from public.committees where status = 'running'),
    'draws_this_month', (select count(*) from public.rounds
       where drawn_at is not null
         and date_trunc('month', drawn_at at time zone 'Asia/Dhaka') = date_trunc('month', v_today::timestamp)),
    'daily', (select jsonb_agg(jsonb_build_object(
         'day', to_char(d.day, 'YYYY-MM-DD'),
         'users', (select count(*) from public.profiles p where (p.created_at at time zone 'Asia/Dhaka')::date = d.day),
         'committees', (select count(*) from public.committees c where (c.created_at at time zone 'Asia/Dhaka')::date = d.day))
         order by d.day)
       from (select (v_today - g)::date as day from generate_series(0, 29) g) d),
    'recent_draws', coalesce((select jsonb_agg(x order by x.drawn_at desc) from (
         select r.committee_id, c.name as committee_name, r.number, s.label as winner_label, r.pot, r.drawn_at
         from public.rounds r
           join public.committees c on c.id = r.committee_id
           left join public.shares s on s.id = r.winner_share_id
         where r.drawn_at is not null
         order by r.drawn_at desc limit 10) x), '[]'::jsonb));
end $$;
revoke execute on function public.admin_dashboard() from public, anon;
grant execute on function public.admin_dashboard() to authenticated, service_role;

-- ---------- admin_list_committees ----------
create or replace function public.admin_list_committees(p_q text default null, p_status text default null,
  p_mode text default null, p_blocked boolean default null, p_limit int default 25, p_offset int default 0)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_limit int := least(greatest(coalesce(p_limit, 25), 1), 100);
  v_offset int := greatest(coalesce(p_offset, 0), 0);
  v_q text := nullif(trim(coalesce(p_q, '')), '');
  v_phone text;
  v_res jsonb;
begin
  perform public._require_permission('committees.view');
  v_phone := case when v_q is null then null else public._search_phone(v_q) end;
  with f as (
    select c.id, c.name, c.join_code, c.status::text as status, c.kisti_mode, c.is_blocked, c.manager_id,
           mp.full_name as manager_name, mp.phone as manager_phone,
           (select count(*) from public.committee_members m where m.committee_id = c.id and m.status = 'approved')::int as members,
           (select count(*) from public.shares s where s.committee_id = c.id)::int as shares,
           (select count(*) from public.rounds r where r.committee_id = c.id and r.drawn_at is not null)::int as rounds_drawn,
           (select count(*) from public.rounds r where r.committee_id = c.id)::int as rounds_total,
           c.created_at
    from public.committees c
      left join public.profiles mp on mp.id = c.manager_id
    where (v_q is null
           or c.name ilike '%' || public._like_escape(v_q) || '%'
           or c.join_code like upper(public._like_escape(v_q)) || '%'
           or (v_phone is not null and mp.phone = v_phone))
      and (nullif(p_status, '') is null or c.status::text = p_status)
      and (nullif(p_mode, '') is null or c.kisti_mode = p_mode)
      and (p_blocked is null or c.is_blocked = p_blocked)
  )
  select jsonb_build_object(
    'rows', coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at desc, x.id) from (
        select * from f order by created_at desc, id limit v_limit offset v_offset) x), '[]'::jsonb),
    'total', (select count(*) from f))
  into v_res;
  return v_res;
end $$;
revoke execute on function public.admin_list_committees(text, text, text, boolean, int, int) from public, anon;
grant execute on function public.admin_list_committees(text, text, text, boolean, int, int) to authenticated, service_role;

-- ---------- admin_committee ----------
create or replace function public.admin_committee(p_id uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare c public.committees;
begin
  perform public._require_permission('committees.view');
  select * into c from public.committees where id = p_id;
  if c.id is null then
    raise exception 'কমিটি পাওয়া যায়নি' using hint = 'NOT_FOUND';
  end if;
  return jsonb_build_object(
    'committee', (select jsonb_build_object(
        'id', c.id, 'name', c.name, 'join_code', c.join_code, 'status', c.status::text,
        'kisti_mode', c.kisti_mode, 'installment', c.installment, 'draw_amount', c.draw_amount,
        'cadence', c.cadence::text, 'cadence_value', c.cadence_value, 'unpaid_rule', c.unpaid_rule::text,
        'is_blocked', c.is_blocked, 'created_at', c.created_at, 'started_at', c.started_at,
        'manager_id', c.manager_id, 'manager_name', mp.full_name, 'manager_phone', mp.phone)
      from (select 1) one left join public.profiles mp on mp.id = c.manager_id),
    'members', coalesce((select jsonb_agg(jsonb_build_object(
        'id', m.id, 'user_id', m.user_id, 'display_name', m.display_name,
        'phone', coalesce(m.phone, up.phone), 'role', m.role::text, 'status', m.status::text,
        'has_app', m.user_id is not null,
        'shares', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'label', s.label) order by s.created_at, s.id)
                            from public.shares s where s.member_id = m.id), '[]'::jsonb))
        order by m.requested_at, m.id)
      from public.committee_members m left join public.profiles up on up.id = m.user_id
      where m.committee_id = c.id), '[]'::jsonb),
    'rounds', coalesce((select jsonb_agg(jsonb_build_object(
        'id', r.id, 'number', r.number, 'scheduled_date', to_char(r.scheduled_date, 'YYYY-MM-DD'),
        'status', r.status::text, 'pot', r.pot, 'winner_label', s.label, 'drawn_at', r.drawn_at,
        'payout_given_at', to_char(r.payout_given_at, 'YYYY-MM-DD'), 'payout_method', r.payout_method)
        order by r.number)
      from public.rounds r left join public.shares s on s.id = r.winner_share_id
      where r.committee_id = c.id), '[]'::jsonb),
    'cancelled', coalesce((select jsonb_agg(jsonb_build_object(
        'id', d.id, 'round_number', r.number, 'winner_label', s.label, 'drawn_at', d.drawn_at,
        'cancelled_at', d.cancelled_at, 'reason', d.reason)
        order by d.cancelled_at desc, d.id)
      from public.cancelled_draws d
        left join public.rounds r on r.id = d.round_id
        left join public.shares s on s.id = d.winner_share_id
      where d.committee_id = c.id), '[]'::jsonb),
    'manager_candidates', coalesce((select jsonb_agg(jsonb_build_object(
        'user_id', m.user_id, 'display_name', m.display_name, 'phone', up.phone)
        order by m.display_name, m.id)
      from public.committee_members m join public.profiles up on up.id = m.user_id
      where m.committee_id = c.id and m.status = 'approved' and m.user_id is not null
        and m.user_id <> c.manager_id and not up.is_blocked), '[]'::jsonb));
end $$;
revoke execute on function public.admin_committee(uuid) from public, anon;
grant execute on function public.admin_committee(uuid) to authenticated, service_role;

-- ---------- admin_committee_payments ----------
-- per_draw: one payment per share per round. daily: days counted inside the round's period,
-- taken from public._round_period (the daily-kisti period rule).
create or replace function public.admin_committee_payments(p_id uuid, p_round uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare c public.committees; r public.rounds; v_from date; v_to date; v_days int; v_rows jsonb;
begin
  perform public._require_permission('committees.view');
  select * into c from public.committees where id = p_id;
  select * into r from public.rounds where id = p_round and committee_id = p_id;
  if c.id is null or r.id is null then
    raise exception 'পাওয়া যায়নি' using hint = 'NOT_FOUND';
  end if;
  select p.from_day, p.to_day into v_from, v_to from public._round_period(r.id) p;
  v_days := v_to - v_from + 1;

  if c.kisti_mode = 'daily' then
    select coalesce(jsonb_agg(jsonb_build_object(
        'share_id', s.id, 'label', s.label, 'member_name', m.display_name,
        'paid', coalesce(x.days_paid, 0) >= v_days and v_days > 0,
        'amount', x.amount, 'paid_on', to_char(x.paid_on, 'YYYY-MM-DD'), 'method', x.method,
        'days_paid', coalesce(x.days_paid, 0), 'days_total', v_days)
        order by s.created_at, s.id), '[]'::jsonb)
    into v_rows
    from public.shares s
      join public.committee_members m on m.id = s.member_id
      left join lateral (
        select count(distinct p.for_date)::int as days_paid, sum(p.amount)::int as amount, max(p.paid_on) as paid_on,
               (array_agg(p.method order by p.paid_on desc, p.created_at desc))[1] as method
        from public.payments p
        where p.round_id = r.id and p.share_id = s.id and p.for_date between v_from and v_to) x on true
    where s.committee_id = c.id;
  else
    select coalesce(jsonb_agg(jsonb_build_object(
        'share_id', s.id, 'label', s.label, 'member_name', m.display_name,
        'paid', p.id is not null, 'amount', p.amount, 'paid_on', to_char(p.paid_on, 'YYYY-MM-DD'),
        'method', p.method, 'days_paid', null, 'days_total', null)
        order by s.created_at, s.id), '[]'::jsonb)
    into v_rows
    from public.shares s
      join public.committee_members m on m.id = s.member_id
      left join public.payments p on p.round_id = r.id and p.share_id = s.id
    where s.committee_id = c.id;
  end if;

  return jsonb_build_object('mode', c.kisti_mode,
    'period_from', to_char(v_from, 'YYYY-MM-DD'), 'period_to', to_char(v_to, 'YYYY-MM-DD'), 'rows', v_rows);
end $$;
revoke execute on function public.admin_committee_payments(uuid, uuid) from public, anon;
grant execute on function public.admin_committee_payments(uuid, uuid) to authenticated, service_role;

-- ---------- admin_committee_activity ----------
create or replace function public.admin_committee_activity(p_id uuid, p_limit int default 50) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public._require_permission('committees.view');
  return coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at desc, x.id) from (
    select a.id, p.full_name as actor_name, a.table_name, a.action, a.old_data, a.new_data, a.created_at
    from public.activity_log a left join public.profiles p on p.id = a.actor_id
    where a.committee_id = p_id
    order by a.created_at desc, a.id
    limit least(greatest(coalesce(p_limit, 50), 1), 200)) x), '[]'::jsonb);
end $$;
revoke execute on function public.admin_committee_activity(uuid, int) from public, anon;
grant execute on function public.admin_committee_activity(uuid, int) to authenticated, service_role;

-- ---------- admin_list_users ----------
create or replace function public.admin_list_users(p_q text default null, p_blocked boolean default null,
  p_managers boolean default null, p_deleting boolean default null, p_limit int default 25, p_offset int default 0)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_limit int := least(greatest(coalesce(p_limit, 25), 1), 100);
  v_offset int := greatest(coalesce(p_offset, 0), 0);
  v_q text := nullif(trim(coalesce(p_q, '')), '');
  v_phone text;
  v_res jsonb;
begin
  perform public._require_permission('users.view');
  v_phone := case when v_q is null then null else public._search_phone(v_q) end;
  with f as (
    select p.id, p.full_name, p.phone, p.email, p.email_verified, p.avatar_url, p.is_blocked,
           exists (select 1 from public.admins a where a.user_id = p.id) as is_admin,
           (select count(*) from public.committee_members m where m.user_id = p.id and m.status = 'approved')::int as committees,
           (select count(*) from public.committees c where c.manager_id = p.id and c.status <> 'finished')::int as managing,
           exists (select 1 from public.deletion_requests d where d.user_id = p.id) as deletion_requested,
           p.created_at
    from public.profiles p
    where (v_q is null
           or (v_phone is not null and p.phone = v_phone)
           or (v_phone is null and p.full_name ilike '%' || public._like_escape(v_q) || '%'))
      and (p_blocked is null or p.is_blocked = p_blocked)
      and (p_deleting is null or exists (select 1 from public.deletion_requests d where d.user_id = p.id) = p_deleting)
  ), g as (
    select * from f where p_managers is null or (managing > 0) = p_managers
  )
  select jsonb_build_object(
    'rows', coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at desc, x.id) from (
        select * from g order by created_at desc, id limit v_limit offset v_offset) x), '[]'::jsonb),
    'total', (select count(*) from g))
  into v_res;
  return v_res;
end $$;
revoke execute on function public.admin_list_users(text, boolean, boolean, boolean, int, int) from public, anon;
grant execute on function public.admin_list_users(text, boolean, boolean, boolean, int, int) to authenticated, service_role;

-- ---------- admin_user ----------
create or replace function public.admin_user(p_id uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare p public.profiles;
begin
  perform public._require_permission('users.view');
  select * into p from public.profiles where id = p_id;
  if p.id is null then
    raise exception 'ইউজার পাওয়া যায়নি' using hint = 'NOT_FOUND';
  end if;
  return jsonb_build_object(
    'profile', jsonb_build_object('id', p.id, 'full_name', p.full_name, 'phone', p.phone, 'email', p.email,
        'email_verified', p.email_verified, 'avatar_url', p.avatar_url, 'is_blocked', p.is_blocked,
        'must_change_password', p.must_change_password, 'created_at', p.created_at),
    'admin', (select jsonb_build_object('role_name', r.name, 'is_super', r.is_locked, 'disabled_at', a.disabled_at)
              from public.admins a join public.admin_roles r on r.id = a.role_id where a.user_id = p.id),
    'committees', coalesce((select jsonb_agg(jsonb_build_object(
        'committee_id', c.id, 'name', c.name, 'status', c.status::text, 'role', m.role::text,
        'member_status', m.status::text,
        'shares', (select count(*) from public.shares s where s.member_id = m.id))
        order by c.created_at desc, c.id)
      from public.committee_members m join public.committees c on c.id = m.committee_id
      where m.user_id = p.id), '[]'::jsonb),
    'managed_active', coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name)
        order by c.created_at desc, c.id)
      from public.committees c where c.manager_id = p.id and c.status <> 'finished'), '[]'::jsonb),
    'last_seen', (select t.updated_at from public.device_tokens t where t.user_id = p.id
                  order by t.updated_at desc limit 1),
    'app_version', (select t.app_version from public.device_tokens t where t.user_id = p.id
                    order by t.updated_at desc limit 1),
    'deletion', (select jsonb_build_object('requested_at', d.requested_at, 'purge_after', d.purge_after)
                 from public.deletion_requests d where d.user_id = p.id));
end $$;
revoke execute on function public.admin_user(uuid) from public, anon;
grant execute on function public.admin_user(uuid) to authenticated, service_role;
