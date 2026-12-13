\ir _helpers.sql
set client_min_messages = warning;
\ir ../migrations/20261213000200_admin_guards.sql
\ir ../migrations/20261213000300_admin_reads.sql
reset client_min_messages;
\set a '''00000000-0000-0000-0000-00000000000a'''
\set s '''00000000-0000-0000-0000-0000000000a5'''
\set b '''00000000-0000-0000-0000-00000000000b'''
\set m '''00000000-0000-0000-0000-0000000000a1'''
select pg_temp.new_user(:a, 'সুপার', '01712345678');
select pg_temp.new_user(:s, 'সাপোর্ট', '01612345678');
select pg_temp.new_user(:b, 'রহিম', '01812990011');
select pg_temp.new_user(:m, 'মিলন', '01512345678');
select set_config('t.today', ((now() at time zone 'Asia/Dhaka')::date)::text, false);

-- ---------- seeds ----------
select pg_temp.as_admin_db();
insert into public.admin_roles (name, permissions) values ('Support', array['users.view']);
insert into public.admins (user_id, role_id) select :a, id from public.admin_roles where name = 'Super Admin';
insert into public.admins (user_id, role_id) select :s, id from public.admin_roles where name = 'Support';
-- the live database may already hold data: totals are compared against this baseline
select set_config('t.base_c', count(*)::text, false) from public.committees;
select set_config('t.base_u', count(*)::text, false) from public.profiles;
select set_config('t.base_run', count(*)::text, false) from public.committees where status = 'running';

select pg_temp.as_user(:b);
select set_config('t.r', public.create_committee('টেস্ট চলমান', 1000, 'monthly_day', 10, '2027-01-10', 'exclude')::text, false);
select set_config('t.rcode', (select join_code from public.committees where id = current_setting('t.r')::uuid), false);
select set_config('t.rmb', (select id::text from public.committee_members where committee_id = current_setting('t.r')::uuid and user_id = :b), false);
select public.add_shares(current_setting('t.rmb')::uuid, 1);
select public.add_offline_member(current_setting('t.r')::uuid, 'অফলাইন করিম', '01712000000', 1);
select pg_temp.as_user(:m);
select set_config('t.mreq', public.request_join(current_setting('t.rcode'))::text, false);
select pg_temp.as_user(:b);
select public.respond_join_request(current_setting('t.mreq')::uuid, true, 1, null);
select public.start_committee(current_setting('t.r')::uuid);
select set_config('t.r1', (select id::text from public.rounds where committee_id = current_setting('t.r')::uuid and number = 1), false);
select set_config('t.rs', (select id::text from public.shares where member_id = current_setting('t.rmb')::uuid limit 1), false);
select public.record_payment(current_setting('t.r1')::uuid, current_setting('t.rs')::uuid, '2027-01-05', 'bkash', null, null);
select set_config('t.setup', public.create_committee('টেস্ট সেটআপ', 500, 'monthly_day', 10, '2027-02-10', 'exclude')::text, false);
-- daily committee, every 10 days: round 1 period = today .. today + 9 (10 days)
select set_config('t.d', public.create_committee(p_name => 'টেস্ট দৈনিক', p_installment => 100, p_cadence => 'every_n_days',
  p_cadence_value => 10, p_first_draw => current_setting('t.today')::date + 9, p_unpaid_rule => 'exclude',
  p_kisti_mode => 'daily', p_draw_amount => 10000)::text, false);
select public.add_shares((select id from public.committee_members where committee_id = current_setting('t.d')::uuid and user_id = :b), 3);
select public.start_committee(current_setting('t.d')::uuid);
select set_config('t.dr1', (select id::text from public.rounds where committee_id = current_setting('t.d')::uuid and number = 1), false);
select set_config('t.ds', (select id::text from public.shares where committee_id = current_setting('t.d')::uuid order by created_at, id limit 1), false);
select public.record_payment_days(current_setting('t.ds')::uuid, current_setting('t.today')::date,
  current_setting('t.today')::date + 2, current_setting('t.today')::date, 'cash');

-- ---------- guards ----------
select pg_temp.as_user(:b);
select pg_temp.fails($$select public.admin_dashboard()$$, 'NOT_ADMIN', 'b: dashboard');
select pg_temp.fails($$select public.admin_list_committees()$$, 'NOT_ADMIN', 'b: list committees');
select pg_temp.fails($$select public.admin_list_users()$$, 'NOT_ADMIN', 'b: list users');
select pg_temp.as_user(:s);
select pg_temp.fails($$select public.admin_list_committees()$$, 'NO_PERMISSION', 's: list committees');
select pg_temp.fails($$select public.admin_committee(gen_random_uuid())$$, 'NO_PERMISSION', 's: committee');
select pg_temp.ok((public.admin_list_users()->>'total')::int >= 4, 's (users.view): list users works');
select pg_temp.ok(public.admin_dashboard() is not null, 's: dashboard needs only is_admin');
select pg_temp.as_user(:a);

-- ---------- dashboard ----------
select pg_temp.ok((public.admin_dashboard()->>'committees_total')::int = current_setting('t.base_c')::int + 3, 'dashboard: committees_total');
select pg_temp.ok((public.admin_dashboard()->>'users_total')::int = current_setting('t.base_u')::int, 'dashboard: users_total');
select pg_temp.ok((public.admin_dashboard()->>'committees_running')::int = current_setting('t.base_run')::int + 2, 'dashboard: running');
select pg_temp.ok(jsonb_array_length(public.admin_dashboard()->'daily') = 30, 'dashboard: 30 daily points');
select pg_temp.ok((public.admin_dashboard()->'daily'->29->>'day') = current_setting('t.today')
  and (public.admin_dashboard()->'daily'->29->>'users')::int >= 4
  and (public.admin_dashboard()->'daily'->0->>'day')::date = current_setting('t.today')::date - 29, 'dashboard: daily ends today, counts today');
select pg_temp.ok(jsonb_array_length(public.admin_dashboard()->'recent_draws') <= 10, 'dashboard: at most 10 recent draws');

-- ---------- list committees ----------
select pg_temp.ok(public.admin_list_committees('চলমান')->>'total' = '1', 'search by name');
select pg_temp.ok(public.admin_list_committees(current_setting('t.rcode'))->>'total' = '1', 'search by join code');
select pg_temp.ok(public.admin_list_committees(lower(current_setting('t.rcode')))->>'total' = '1', 'join code is case-insensitive');
select pg_temp.ok(public.admin_list_committees('%')->>'total' = '0', '% is not a wildcard');
select pg_temp.ok(public.admin_list_committees('_')->>'total' = '0', '_ is not a wildcard');
select pg_temp.ok(public.admin_list_committees('০১৮১২-৯৯০০১১')->>'total' = '3', 'search by manager phone (bangla digits)');
select pg_temp.ok(public.admin_list_committees('1812990011')->>'total' = '3', 'search by manager phone without 0');
select pg_temp.ok(public.admin_list_committees('টেস্ট', 'setup')->>'total' = '1', 'status filter');
select pg_temp.ok(public.admin_list_committees('টেস্ট', null, 'daily')->>'total' = '1', 'mode filter');
select pg_temp.ok(public.admin_list_committees('টেস্ট', null, null, true)->>'total' = '0', 'blocked filter');
select pg_temp.ok(jsonb_array_length(public.admin_list_committees('টেস্ট', null, null, null, 1, 1)->'rows') = 1
  and public.admin_list_committees('টেস্ট', null, null, null, 1, 1)->>'total' = '3', 'limit 1 offset 1');
select pg_temp.ok(jsonb_array_length(public.admin_list_committees('টেস্ট', null, null, null, 1, 10)->'rows') = 0
  and public.admin_list_committees('টেস্ট', null, null, null, 1, 10)->>'total' = '3', 'offset past the end: no rows, total kept');
select pg_temp.ok(jsonb_array_length(public.admin_list_committees('টেস্ট', null, null, null, 0, -5)->'rows') = 1, 'limit clamps to 1, offset to 0');
select pg_temp.ok((select (x->>'members')::int = 3 and (x->>'shares')::int = 3 and (x->>'rounds_total')::int = 3
  and (x->>'rounds_drawn')::int = 0 and x->>'manager_name' = 'রহিম' and x->>'status' = 'running'
  from jsonb_array_elements(public.admin_list_committees('চলমান')->'rows') x), 'row counts');

-- ---------- committee detail ----------
select pg_temp.ok((select count(*) = 1 from jsonb_array_elements(public.admin_committee(current_setting('t.r')::uuid)->'members') x
  where x->>'display_name' = 'অফলাইন করিম' and (x->>'has_app')::boolean = false and x->>'user_id' is null), 'offline member: has_app false');
select pg_temp.ok((select count(*) = 1 from jsonb_array_elements(public.admin_committee(current_setting('t.r')::uuid)->'members') x
  where (x->>'user_id')::uuid = :m and (x->>'has_app')::boolean and jsonb_array_length(x->'shares') = 1), 'app member with shares');
select pg_temp.ok((select count(*) = 1 from jsonb_array_elements(public.admin_committee(current_setting('t.r')::uuid)->'manager_candidates') x
  where (x->>'user_id')::uuid = :m), 'candidates: m present');
select pg_temp.ok(jsonb_array_length(public.admin_committee(current_setting('t.r')::uuid)->'manager_candidates') = 1,
  'candidates: no offline member, no current manager');
select pg_temp.ok(jsonb_array_length(public.admin_committee(current_setting('t.r')::uuid)->'rounds') = 3
  and public.admin_committee(current_setting('t.r')::uuid)#>>'{committee,manager_phone}' = '+8801812990011', 'rounds and manager');
select pg_temp.as_admin_db();
update public.profiles set is_blocked = true where id = :m;
select pg_temp.as_user(:a);
select pg_temp.ok(jsonb_array_length(public.admin_committee(current_setting('t.r')::uuid)->'manager_candidates') = 0, 'candidates: blocked user excluded');
select pg_temp.fails($$select public.admin_committee(gen_random_uuid())$$, 'NOT_FOUND', 'unknown committee');

-- ---------- payments ----------
select pg_temp.ok((select (x->>'paid')::boolean and (x->>'amount')::int = 1000 and x->>'method' = 'bkash' and x->'days_total' = 'null'::jsonb
  from jsonb_array_elements(public.admin_committee_payments(current_setting('t.r')::uuid, current_setting('t.r1')::uuid)->'rows') x
  where (x->>'share_id')::uuid = current_setting('t.rs')::uuid), 'per_draw: paid row, days null');
select pg_temp.ok((select count(*) = 2 from jsonb_array_elements(public.admin_committee_payments(current_setting('t.r')::uuid, current_setting('t.r1')::uuid)->'rows') x
  where not (x->>'paid')::boolean and x->>'amount' is null), 'per_draw: unpaid shares listed');
select pg_temp.ok((select x->>'days_total' = '10' and x->>'days_paid' = '3' and not (x->>'paid')::boolean and (x->>'amount')::int = 300
  from jsonb_array_elements(public.admin_committee_payments(current_setting('t.d')::uuid, current_setting('t.dr1')::uuid)->'rows') x
  where (x->>'share_id')::uuid = current_setting('t.ds')::uuid), 'daily: 3 of 10 days, 300');
select pg_temp.ok((select count(*) = 2 from jsonb_array_elements(public.admin_committee_payments(current_setting('t.d')::uuid, current_setting('t.dr1')::uuid)->'rows') x
  where x->>'days_paid' = '0' and x->>'days_total' = '10'), 'daily: untouched shares have 0 of 10 days');
select set_config('t.dpay', public.admin_committee_payments(current_setting('t.d')::uuid, current_setting('t.dr1')::uuid)::text, false);
select pg_temp.as_admin_db();  -- _round_period reads rounds under RLS
select pg_temp.ok((select p.from_day = (r.j->>'period_from')::date and p.to_day = (r.j->>'period_to')::date and r.j->>'mode' = 'daily'
  from (select current_setting('t.dpay')::jsonb as j) r,
       public._round_period(current_setting('t.dr1')::uuid) p), 'daily: period comes from _round_period');
select pg_temp.as_user(:a);
select pg_temp.fails(format($$select public.admin_committee_payments(%L, %L)$$, current_setting('t.d'), current_setting('t.r1')), 'NOT_FOUND', 'round of another committee');

-- ---------- activity ----------
select pg_temp.ok(jsonb_array_length(public.admin_committee_activity(current_setting('t.r')::uuid, 5)) between 1 and 5, 'activity: limited');
select pg_temp.ok(jsonb_array_length(public.admin_committee_activity(gen_random_uuid())) = 0, 'activity: unknown committee is empty');

-- ---------- list users ----------
select pg_temp.ok((public.admin_list_users('০১৮১২-৯৯০০১১')->'rows'->0->>'id')::uuid = :b and public.admin_list_users('০১৮১২-৯৯০০১১')->>'total' = '1', 'users: bangla phone');
select pg_temp.ok((public.admin_list_users('8801812990011')->'rows'->0->>'id')::uuid = :b, 'users: 8801... phone');
select pg_temp.ok((public.admin_list_users('+8801812990011')->'rows'->0->>'id')::uuid = :b, 'users: +880 phone');
select pg_temp.ok((public.admin_list_users('1812990011')->'rows'->0->>'id')::uuid = :b, 'users: phone without leading 0');
select pg_temp.ok(public.admin_list_users('%')->>'total' = '0', 'users: % is not a wildcard');
select pg_temp.ok(public.admin_list_users('মিল')->>'total' = '1', 'users: name search');
select pg_temp.ok(public.admin_list_users('মিল', true)->>'total' = '1' and public.admin_list_users('মিল', false)->>'total' = '0', 'users: blocked filter');
select pg_temp.ok((select (x->>'managing')::int = 3 and (x->>'committees')::int = 3 and not (x->>'is_admin')::boolean
  from jsonb_array_elements(public.admin_list_users('01812990011')->'rows') x), 'users: counts');
select pg_temp.ok(public.admin_list_users('সুপার')->'rows'->0->>'is_admin' = 'true', 'users: is_admin flag');
select pg_temp.ok((public.admin_list_users(null, null, true, null, 100)->>'total')::int >= 1
  and not exists (select 1 from jsonb_array_elements(public.admin_list_users(null, null, true, null, 100)->'rows') x where (x->>'id')::uuid = :a), 'users: managers filter');
select pg_temp.ok(public.admin_list_users('মিল', null, null, true)->>'total' = '0', 'users: deleting filter');

-- ---------- user detail ----------
select pg_temp.ok((select count(*) = 1 from jsonb_array_elements(public.admin_user(:b)->'managed_active') x
  where (x->>'id')::uuid = current_setting('t.r')::uuid), 'user: managed_active holds the running committee');
select pg_temp.ok(jsonb_array_length(public.admin_user(:b)->'committees') = 3 and public.admin_user(:b)->'admin' = 'null'::jsonb
  and public.admin_user(:b)->'deletion' = 'null'::jsonb and public.admin_user(:b)->'last_seen' = 'null'::jsonb, 'user: committees, no admin, no deletion, never seen');
select pg_temp.ok(public.admin_user(:s)#>>'{admin,role_name}' = 'Support' and public.admin_user(:a)#>>'{admin,is_super}' = 'true', 'user: admin info');
select pg_temp.as_admin_db();
insert into public.device_tokens (user_id, token, platform, app_version) values (:b, 'tok-old', 'android', '1.0.0');
alter table public.device_tokens disable trigger device_tokens_updated_at;
update public.device_tokens set updated_at = now() - interval '1 day' where token = 'tok-old';
alter table public.device_tokens enable trigger device_tokens_updated_at;
insert into public.device_tokens (user_id, token, platform, app_version) values (:b, 'tok-new', 'android', '1.1.0');
insert into public.deletion_requests (user_id) values (:m);
select pg_temp.as_user(:a);
select pg_temp.ok(public.admin_user(:b)->>'app_version' = '1.1.0' and public.admin_user(:b)->>'last_seen' is not null, 'user: latest device');
select pg_temp.ok(public.admin_user(:m)#>>'{deletion,purge_after}' is not null and public.admin_user(:m)#>>'{profile,is_blocked}' = 'true', 'user: deletion info');
select pg_temp.ok(public.admin_list_users('মিল', null, null, true)->>'total' = '1', 'users: deleting filter finds the request');
select pg_temp.fails($$select public.admin_user(gen_random_uuid())$$, 'NOT_FOUND', 'unknown user');
rollback;
