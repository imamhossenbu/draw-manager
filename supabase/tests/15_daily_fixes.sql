\ir _helpers.sql
set client_min_messages = warning;
\ir ../migrations/20261212000100_daily_kisti.sql
\ir ../migrations/20261213000100_daily_fixes.sql
reset client_min_messages;
\set a '''00000000-0000-0000-0000-00000000000a'''
\set b '''00000000-0000-0000-0000-00000000000b'''
\set c '''00000000-0000-0000-0000-00000000000c'''
select pg_temp.new_user(:a, 'করিম', '01712345678');
select pg_temp.new_user(:b, 'রহিম', '01812990011');
select pg_temp.new_user(:c, 'বাইরের', '01612345678');
select set_config('t.today', ((now() at time zone 'Asia/Dhaka')::date)::text, false);

-- ---------- setup: daily committee (a manages, 2 shares; b 1 share), every 10 days ----------
select pg_temp.as_user(:a);
select set_config('t.d', public.create_committee(p_name => 'দৈনিক', p_installment => 100, p_cadence => 'every_n_days',
  p_cadence_value => 10, p_first_draw => current_setting('t.today')::date + 9, p_unpaid_rule => 'exclude',
  p_kisti_mode => 'daily', p_draw_amount => 10000)::text, false);
select set_config('t.dcode', (select join_code from public.committees where id = current_setting('t.d')::uuid), false);
select public.add_shares((select id from public.committee_members where committee_id = current_setting('t.d')::uuid and user_id = :a), 2);
select pg_temp.as_user(:b); select set_config('t.rb', public.request_join(current_setting('t.dcode'))::text, false);
select pg_temp.as_user(:a);
select public.respond_join_request(current_setting('t.rb')::uuid, true, 1, null);

-- ---------- preview_join_code: kisti_mode and draw_amount (item 3) ----------
select pg_temp.as_user(:c);
select pg_temp.ok((select kisti_mode = 'daily' and draw_amount = 10000 and installment = 100
  from public.preview_join_code(current_setting('t.dcode'))), 'preview: daily committee shows kisti_mode and draw_amount');
select pg_temp.as_user(:a);
select set_config('t.p', public.create_committee('মাসিক', 5000, 'monthly_day', 10, '2027-01-10', 'exclude')::text, false);
select set_config('t.pcode', (select join_code from public.committees where id = current_setting('t.p')::uuid), false);
select pg_temp.as_user(:c);
select pg_temp.ok((select kisti_mode = 'per_draw' and draw_amount is null and installment = 5000
  from public.preview_join_code(current_setting('t.pcode'))),
  'preview: per_draw committee unchanged, draw_amount null');
select pg_temp.fails($$select * from public.preview_join_code('DRW-XXXX')$$, 'INVALID_CODE', 'preview: unknown code still refused');
select pg_temp.as_admin_db();
select pg_temp.ok(not has_function_privilege('anon', 'public.preview_join_code(text)', 'execute'), 'preview: anon cannot execute');
select pg_temp.ok(has_function_privilege('authenticated', 'public.preview_join_code(text)', 'execute'), 'preview: authenticated can execute');

-- ---------- round_paid_days (item 2) ----------
select pg_temp.as_user(:a);
select public.start_committee(current_setting('t.d')::uuid);
select set_config('t.r1', (select id::text from public.rounds where committee_id = current_setting('t.d')::uuid and number = 1), false);
select set_config('t.r2', (select id::text from public.rounds where committee_id = current_setting('t.d')::uuid and number = 2), false);
select set_config('t.s1', (select s.id::text from public.shares s join public.committee_members m on m.id = s.member_id
  where s.committee_id = current_setting('t.d')::uuid and m.user_id = :a order by s.label limit 1), false);
select set_config('t.s2', (select s.id::text from public.shares s join public.committee_members m on m.id = s.member_id
  where s.committee_id = current_setting('t.d')::uuid and m.user_id = :a order by s.label desc limit 1), false);
select set_config('t.sb', (select s.id::text from public.shares s join public.committee_members m on m.id = s.member_id
  where s.committee_id = current_setting('t.d')::uuid and m.user_id = :b), false);
-- s1: 4 days of r1 + 2 days of r2; sb: 1 day of r1; s2: nothing
select public.record_payment_days(current_setting('t.s1')::uuid, current_setting('t.today')::date,
  current_setting('t.today')::date + 3, current_setting('t.today')::date, 'cash');
select public.record_payment_days(current_setting('t.s1')::uuid, current_setting('t.today')::date + 10,
  current_setting('t.today')::date + 11, current_setting('t.today')::date, 'cash');
select public.record_payment_days(current_setting('t.sb')::uuid, current_setting('t.today')::date + 9,
  current_setting('t.today')::date + 9, current_setting('t.today')::date, 'cash');
select pg_temp.as_user(:b);
select pg_temp.ok((select paid_days = 4 from public.round_paid_days(current_setting('t.r1')::uuid)
  where share_id = current_setting('t.s1')::uuid), 'paid_days: s1 has 4 days in r1 (r2 days not counted)');
select pg_temp.ok((select paid_days = 1 from public.round_paid_days(current_setting('t.r1')::uuid)
  where share_id = current_setting('t.sb')::uuid), 'paid_days: sb has 1 day in r1 (draw day counted)');
select pg_temp.ok(not exists (select 1 from public.round_paid_days(current_setting('t.r1')::uuid)
  where share_id = current_setting('t.s2')::uuid and paid_days > 0), 'paid_days: s2 has none');
select pg_temp.ok((select paid_days = 2 from public.round_paid_days(current_setting('t.r2')::uuid)
  where share_id = current_setting('t.s1')::uuid), 'paid_days: s1 has 2 days in r2');
select pg_temp.as_user(:c);
select pg_temp.fails($$select * from public.round_paid_days(current_setting('t.r1')::uuid)$$, 'NOT_MEMBER', 'paid_days: non-member refused');
select pg_temp.fails($$select * from public.round_paid_days('00000000-0000-0000-0000-000000000099')$$, 'NOT_MEMBER', 'paid_days: unknown round refused');
select pg_temp.as_admin_db();
select pg_temp.ok(not has_function_privilege('anon', 'public.round_paid_days(uuid)', 'execute'), 'paid_days: anon cannot execute');
select pg_temp.ok(has_function_privilege('authenticated', 'public.round_paid_days(uuid)', 'execute'), 'paid_days: authenticated can execute');
rollback;
