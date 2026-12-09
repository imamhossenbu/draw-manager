\ir _helpers.sql
\set a '''00000000-0000-0000-0000-00000000000a'''
\set b '''00000000-0000-0000-0000-00000000000b'''
\set c '''00000000-0000-0000-0000-00000000000c'''
\set d '''00000000-0000-0000-0000-00000000000d'''
select pg_temp.new_user(:a, 'করিম', '01712345678');
select pg_temp.new_user(:b, 'রহিম', '01812990011');
select pg_temp.new_user(:c, 'সালমা', '01912345678');
select pg_temp.new_user(:d, 'বাইরের', '01612345678');

-- ---------- _draw_dates ----------
select pg_temp.ok(public._draw_dates('monthly_day', 31, '2027-01-31', 4) = array['2027-01-31','2027-02-28','2027-03-31','2027-04-30']::date[], 'month-end clamps and returns');
select pg_temp.ok(public._draw_dates('monthly_day', 10, '2027-01-10', 2) = array['2027-01-10','2027-02-10']::date[], 'monthly 10th');
select pg_temp.ok(public._draw_dates('every_n_days', 15, '2027-01-01', 3) = array['2027-01-01','2027-01-16','2027-01-31']::date[], 'every 15 days');
select pg_temp.ok(public._draw_dates('monthly_day', 10, '2027-01-05', 3) = array['2027-01-05','2027-02-10','2027-03-10']::date[], 'monthly: first date authoritative even if day differs');
select pg_temp.ok(public._draw_dates('monthly_day', 30, '2027-11-30', 4) = array['2027-11-30','2027-12-30','2028-01-30','2028-02-29']::date[], 'monthly crosses year, leap Feb');

-- ---------- setup ----------
select pg_temp.as_user(:a);
select set_config('t.c', public.create_committee('মাসিক ৫০০০', 5000, 'monthly_day', 10, '2027-01-10', 'exclude')::text, false);
select set_config('t.code', (select join_code from public.committees where id = current_setting('t.c')::uuid), false);
select set_config('t.ma', (select id::text from public.committee_members where committee_id = current_setting('t.c')::uuid and user_id = :a), false);
select public.add_shares(current_setting('t.ma')::uuid, 1);
select pg_temp.as_user(:b);
select set_config('t.breq', public.request_join(current_setting('t.code'))::text, false);
select pg_temp.as_user(:c);
select public.request_join(current_setting('t.code'));
select pg_temp.as_user(:a);
select public.respond_join_request(current_setting('t.breq')::uuid, true, 2, null);

-- ---------- start guards ----------
select pg_temp.as_user(:b);
select pg_temp.fails($$select public.start_committee(current_setting('t.c')::uuid)$$, 'NOT_MANAGER', 'non-manager start');
select pg_temp.as_user(:d);
select pg_temp.fails($$select public.start_committee(current_setting('t.c')::uuid)$$, 'NOT_MANAGER', 'outsider start');
select pg_temp.as_user(:a);
-- one-share committee
select set_config('t.c1', public.create_committee('একজন', 5000, 'monthly_day', 10, '2027-01-10', 'exclude')::text, false);
select public.add_shares((select id from public.committee_members where committee_id = current_setting('t.c1')::uuid and user_id = :a), 1);
select pg_temp.fails($$select public.start_committee(current_setting('t.c1')::uuid)$$, 'NOT_ENOUGH_SHARES', 'one share cannot start');
select pg_temp.ok((select status from public.committees where id = current_setting('t.c1')::uuid) = 'setup', 'still setup after failure');
select pg_temp.ok((select count(*) from public.rounds where committee_id = current_setting('t.c1')::uuid) = 0, 'no rounds after failure');

-- ---------- start ----------
select pg_temp.ok(public.start_committee(current_setting('t.c')::uuid) = 3, 'start returns round count 3');
select pg_temp.ok((select status = 'running' and started_at is not null from public.committees where id = current_setting('t.c')::uuid), 'running and started_at set');
select pg_temp.ok((select count(*) from public.rounds where committee_id = current_setting('t.c')::uuid) = 3, '3 rounds');
select pg_temp.ok((select array_agg(number order by number) from public.rounds where committee_id = current_setting('t.c')::uuid) = array[1,2,3], 'numbers 1..3');
select pg_temp.ok((select bool_and(pot = 15000 and status = 'upcoming' and winner_share_id is null and cancel_count = 0) from public.rounds where committee_id = current_setting('t.c')::uuid), 'pot 3*5000, upcoming');
select pg_temp.ok((select array_agg(scheduled_date order by number) from public.rounds where committee_id = current_setting('t.c')::uuid) = array['2027-01-10','2027-02-10','2027-03-10']::date[], 'round dates');
select pg_temp.fails($$select public.start_committee(current_setting('t.c')::uuid)$$, 'COMMITTEE_NOT_SETUP', 'start again');
select pg_temp.fails($$select public.add_shares(current_setting('t.ma')::uuid, 1)$$, 'COMMITTEE_RUNNING', 'add_shares after start');
select pg_temp.ok((select count(*) from public.rounds where committee_id = current_setting('t.c')::uuid) = 3, 'still 3 rounds after second start');

-- ---------- set_round_date ----------
select set_config('t.r1', (select id::text from public.rounds where committee_id = current_setting('t.c')::uuid and number = 1), false);
select set_config('t.r2', (select id::text from public.rounds where committee_id = current_setting('t.c')::uuid and number = 2), false);
select public.set_round_date(current_setting('t.r2')::uuid, '2027-02-20');
select pg_temp.ok((select scheduled_date from public.rounds where id = current_setting('t.r2')::uuid) = '2027-02-20', 'round 2 changed');
select pg_temp.ok((select scheduled_date from public.rounds where committee_id = current_setting('t.c')::uuid and number = 3) = '2027-03-10', 'round 3 unchanged');
select pg_temp.fails($$select public.set_round_date(current_setting('t.r2')::uuid, null)$$, 'INVALID_DATE', 'null date');
select pg_temp.as_user(:b);
select pg_temp.fails($$select public.set_round_date(current_setting('t.r2')::uuid, '2027-02-21')$$, 'NOT_MANAGER', 'non-manager set date');
-- drawn round
select pg_temp.as_admin_db();
update public.rounds set status = 'drawn' where id = current_setting('t.r1')::uuid;
select pg_temp.as_user(:a);
select pg_temp.fails($$select public.set_round_date(current_setting('t.r1')::uuid, '2027-01-12')$$, 'ROUND_DRAWN', 'drawn round date locked');

-- ---------- RLS ----------
select pg_temp.as_user(:b);
select pg_temp.ok((select count(*) from public.rounds) = 3, 'member sees all rounds');
select pg_temp.as_user(:c);
select pg_temp.ok((select count(*) from public.rounds) = 0, 'pending user sees 0 rounds');
select pg_temp.as_user(:d);
select pg_temp.ok((select count(*) from public.rounds) = 0, 'outsider sees 0 rounds');
select pg_temp.as_user(:b);
select pg_temp.fails($$insert into public.rounds (committee_id, number, scheduled_date) values (current_setting('t.c')::uuid, 9, '2027-09-09')$$, 'row-level security', 'no direct insert');
rollback;
