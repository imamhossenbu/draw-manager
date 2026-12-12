\ir _helpers.sql
set client_min_messages = warning;
\ir ../migrations/20261212000100_daily_kisti.sql
reset client_min_messages;
\set a '''00000000-0000-0000-0000-00000000000a'''
\set b '''00000000-0000-0000-0000-00000000000b'''
select pg_temp.new_user(:a, 'করিম', '01712345678');
select pg_temp.new_user(:b, 'রহিম', '01812990011');
select set_config('t.today', ((now() at time zone 'Asia/Dhaka')::date)::text, false);

-- =====================================================================
-- Task 1: schema, create/start, period helpers
-- =====================================================================
select pg_temp.ok(public._dhaka_today() = current_setting('t.today')::date, '_dhaka_today is the Dhaka date');

-- ---------- daily committee, every 10 days, first draw = today + 9 ----------
select pg_temp.as_user(:a);
select set_config('t.c', public.create_committee(p_name => 'দৈনিক', p_installment => 100, p_cadence => 'every_n_days',
  p_cadence_value => 10, p_first_draw => current_setting('t.today')::date + 9, p_unpaid_rule => 'exclude',
  p_kisti_mode => 'daily', p_draw_amount => 10000)::text, false);
select pg_temp.ok((select kisti_mode = 'daily' and draw_amount = 10000 from public.committees where id = current_setting('t.c')::uuid), 'daily committee stores mode and draw amount');
select public.add_shares((select id from public.committee_members where committee_id = current_setting('t.c')::uuid and user_id = :a), 3);
select pg_temp.ok(public.start_committee(current_setting('t.c')::uuid) = 3, 'daily committee started with 3 rounds');
select set_config('t.r1', (select id::text from public.rounds where committee_id = current_setting('t.c')::uuid and number = 1), false);
select set_config('t.r2', (select id::text from public.rounds where committee_id = current_setting('t.c')::uuid and number = 2), false);
select pg_temp.ok((select bool_and(pot = 10000) and count(*) = 3 from public.rounds where committee_id = current_setting('t.c')::uuid), 'daily: every pot = draw_amount');
select pg_temp.as_admin_db();
select pg_temp.ok((select from_day = current_setting('t.today')::date and to_day = current_setting('t.today')::date + 9
  from public._round_period(current_setting('t.r1')::uuid)), 'round 1 period = (today, today + 9)');
select pg_temp.ok((select from_day = current_setting('t.today')::date + 10 and to_day = current_setting('t.today')::date + 19
  from public._round_period(current_setting('t.r2')::uuid)), 'round 2 period = (today + 10, today + 19)');
select pg_temp.ok(public._round_for_day(current_setting('t.c')::uuid, current_setting('t.today')::date) = current_setting('t.r1')::uuid, 'today -> round 1');
select pg_temp.ok(public._round_for_day(current_setting('t.c')::uuid, current_setting('t.today')::date + 9) = current_setting('t.r1')::uuid, 'draw day belongs to its own round');
select pg_temp.ok(public._round_for_day(current_setting('t.c')::uuid, current_setting('t.today')::date + 10) = current_setting('t.r2')::uuid, 'today + 10 -> round 2');
select pg_temp.ok(public._round_for_day(current_setting('t.c')::uuid, current_setting('t.today')::date - 1) is null, 'day before start -> null');
select pg_temp.ok(public._round_for_day(current_setting('t.c')::uuid, current_setting('t.today')::date + 30) is null, 'day after last draw -> null');

-- ---------- monthly_day 31: month ends ----------
select pg_temp.as_user(:a);
select set_config('t.cm', public.create_committee(p_name => 'মাসিক দৈনিক', p_installment => 50, p_cadence => 'monthly_day',
  p_cadence_value => 31, p_first_draw => '2027-01-31', p_unpaid_rule => 'warn',
  p_kisti_mode => 'daily', p_draw_amount => 5000)::text, false);
select public.add_shares((select id from public.committee_members where committee_id = current_setting('t.cm')::uuid and user_id = :a), 3);
select public.start_committee(current_setting('t.cm')::uuid);
select pg_temp.as_admin_db();
update public.committees set started_at = '2027-01-01 00:30+06' where id = current_setting('t.cm')::uuid;
select pg_temp.ok((select from_day = '2027-01-01' and to_day = '2027-01-31' from public._round_period(
  (select id from public.rounds where committee_id = current_setting('t.cm')::uuid and number = 1))), 'monthly: round 1 = (2027-01-01, 2027-01-31)');
select pg_temp.ok((select from_day = '2027-02-01' and to_day = '2027-02-28' from public._round_period(
  (select id from public.rounds where committee_id = current_setting('t.cm')::uuid and number = 2))), 'monthly: round 2 = (2027-02-01, 2027-02-28)');
select pg_temp.ok((select from_day = '2027-03-01' and to_day = '2027-03-31' from public._round_period(
  (select id from public.rounds where committee_id = current_setting('t.cm')::uuid and number = 3))), 'monthly: round 3 = (2027-03-01, 2027-03-31)');
select pg_temp.ok(public._round_for_day(current_setting('t.cm')::uuid, '2027-03-01') =
  (select id from public.rounds where committee_id = current_setting('t.cm')::uuid and number = 3), 'monthly: 2027-03-01 -> round 3');

-- ---------- monthly_day 31 through a leap February ----------
select pg_temp.as_user(:a);
select set_config('t.cl', public.create_committee(p_name => 'লিপ', p_installment => 50, p_cadence => 'monthly_day',
  p_cadence_value => 31, p_first_draw => '2028-01-31', p_unpaid_rule => 'exclude',
  p_kisti_mode => 'daily', p_draw_amount => 5000)::text, false);
select public.add_shares((select id from public.committee_members where committee_id = current_setting('t.cl')::uuid and user_id = :a), 3);
select public.start_committee(current_setting('t.cl')::uuid);
select pg_temp.as_admin_db();
select pg_temp.ok((select from_day = '2028-02-01' and to_day = '2028-02-29' from public._round_period(
  (select id from public.rounds where committee_id = current_setting('t.cl')::uuid and number = 2))), 'leap: round 2 = (2028-02-01, 2028-02-29)');
select pg_temp.ok((select from_day = '2028-03-01' and to_day = '2028-03-31' from public._round_period(
  (select id from public.rounds where committee_id = current_setting('t.cl')::uuid and number = 3))), 'leap: round 3 = (2028-03-01, 2028-03-31)');
select pg_temp.ok(public._round_for_day(current_setting('t.cl')::uuid, '2028-02-29') =
  (select id from public.rounds where committee_id = current_setting('t.cl')::uuid and number = 2), 'leap: 2028-02-29 -> round 2');

-- ---------- create_committee validation ----------
select pg_temp.as_user(:a);
select pg_temp.fails($$select public.create_committee(p_name => 'x', p_installment => 100, p_cadence => 'every_n_days',
  p_cadence_value => 10, p_first_draw => '2027-01-10', p_unpaid_rule => 'exclude', p_kisti_mode => 'daily')$$,
  'INVALID_AMOUNT', 'daily without draw_amount');
select pg_temp.fails($$select public.create_committee(p_name => 'x', p_installment => 100, p_cadence => 'every_n_days',
  p_cadence_value => 10, p_first_draw => '2027-01-10', p_unpaid_rule => 'exclude', p_kisti_mode => 'daily', p_draw_amount => 0)$$,
  'INVALID_AMOUNT', 'daily with draw_amount 0');
select pg_temp.ok((select count(*) from pg_proc where proname = 'create_committee' and pronamespace = 'public'::regnamespace) = 1, 'one create_committee');
select pg_temp.ok((select count(*) from pg_proc where proname = 'start_committee' and pronamespace = 'public'::regnamespace) = 1, 'one start_committee');

-- ---------- start_committee with a new first draw date ----------
select set_config('t.cs', public.create_committee(p_name => 'দৈনিক ২', p_installment => 100, p_cadence => 'every_n_days',
  p_cadence_value => 7, p_first_draw => current_setting('t.today')::date + 9, p_unpaid_rule => 'exclude',
  p_kisti_mode => 'daily', p_draw_amount => 2000)::text, false);
select public.add_shares((select id from public.committee_members where committee_id = current_setting('t.cs')::uuid and user_id = :a), 2);
select pg_temp.fails($$select public.start_committee(current_setting('t.cs')::uuid, current_setting('t.today')::date - 1)$$,
  'FIRST_DRAW_BEFORE_START', 'daily: first draw before today');
select pg_temp.ok((select status = 'setup' and first_draw_date = current_setting('t.today')::date + 9 from public.committees where id = current_setting('t.cs')::uuid), 'refused start changed nothing');
select pg_temp.ok(public.start_committee(current_setting('t.cs')::uuid, current_setting('t.today')::date + 5) = 2, 'start with new first draw');
select pg_temp.ok((select first_draw_date = current_setting('t.today')::date + 5 from public.committees where id = current_setting('t.cs')::uuid), 'first_draw_date changed');
select pg_temp.ok((select scheduled_date = current_setting('t.today')::date + 5 from public.rounds where committee_id = current_setting('t.cs')::uuid and number = 1), 'round 1 on the new date');

-- ---------- per_draw unchanged ----------
select set_config('t.cp', public.create_committee(p_name => 'মাসিক', p_installment => 5000, p_cadence => 'monthly_day',
  p_cadence_value => 10, p_first_draw => '2027-01-10', p_unpaid_rule => 'exclude')::text, false);
select pg_temp.ok((select kisti_mode = 'per_draw' and draw_amount is null from public.committees where id = current_setting('t.cp')::uuid), 'old params -> per_draw');
select public.add_shares((select id from public.committee_members where committee_id = current_setting('t.cp')::uuid and user_id = :a), 3);
select pg_temp.ok(public.start_committee(current_setting('t.cp')::uuid) = 3, 'per_draw started');
select pg_temp.ok((select bool_and(pot = 15000) from public.rounds where committee_id = current_setting('t.cp')::uuid), 'per_draw: pot = installment x shares');

-- ---------- payments.for_date follows the committee mode ----------
select set_config('t.sp', (select id::text from public.shares where committee_id = current_setting('t.cp')::uuid order by id limit 1), false);
select set_config('t.rp', (select id::text from public.rounds where committee_id = current_setting('t.cp')::uuid and number = 1), false);
select pg_temp.ok(public.record_payments_bulk(current_setting('t.rp')::uuid, array[current_setting('t.sp')::uuid], '2027-01-05', 'cash') = 1, 'per_draw bulk still works');
select pg_temp.ok(public.record_payments_bulk(current_setting('t.rp')::uuid, array[current_setting('t.sp')::uuid], '2027-01-05', 'cash') = 0, 'per_draw bulk skips existing');
select pg_temp.fails($$select public.record_payment(current_setting('t.rp')::uuid, current_setting('t.sp')::uuid, '2027-01-05', 'cash')$$, 'ALREADY_PAID', 'per_draw duplicate still ALREADY_PAID');
select pg_temp.as_admin_db();
select pg_temp.fails($$insert into public.payments (committee_id, round_id, share_id, amount, paid_on, method, for_date)
  values (current_setting('t.cp')::uuid, current_setting('t.rp')::uuid,
          (select id from public.shares where committee_id = current_setting('t.cp')::uuid order by id desc limit 1), 5000, '2027-01-05', 'cash', '2027-01-05')$$,
  'WRONG_KISTI_MODE', 'per_draw row with for_date refused');
select pg_temp.fails($$insert into public.payments (committee_id, round_id, share_id, amount, paid_on, method)
  values (current_setting('t.c')::uuid, current_setting('t.r1')::uuid,
          (select id from public.shares where committee_id = current_setting('t.c')::uuid limit 1), 100, current_setting('t.today')::date, 'cash')$$,
  'WRONG_KISTI_MODE', 'daily row without for_date refused');
insert into public.payments (committee_id, round_id, share_id, amount, paid_on, method, for_date)
  values (current_setting('t.c')::uuid, current_setting('t.r1')::uuid,
          (select id from public.shares where committee_id = current_setting('t.c')::uuid order by id limit 1), 100, current_setting('t.today')::date, 'cash', current_setting('t.today')::date),
         (current_setting('t.c')::uuid, current_setting('t.r1')::uuid,
          (select id from public.shares where committee_id = current_setting('t.c')::uuid order by id limit 1), 100, current_setting('t.today')::date, 'cash', current_setting('t.today')::date + 1);
select pg_temp.ok((select count(*) from public.payments where committee_id = current_setting('t.c')::uuid) = 2, 'daily: two days for one share in one round');
select pg_temp.fails($$insert into public.payments (committee_id, round_id, share_id, amount, paid_on, method, for_date)
  values (current_setting('t.c')::uuid, current_setting('t.r1')::uuid,
          (select id from public.shares where committee_id = current_setting('t.c')::uuid order by id limit 1), 100, current_setting('t.today')::date, 'cash', current_setting('t.today')::date)$$,
  'duplicate key', 'daily: same share and day only once');
select pg_temp.ok((select count(*) from public.payment_log where committee_id = current_setting('t.c')::uuid and action = 'insert' and for_date = current_setting('t.today')::date + 1) = 1, 'payment_log carries for_date');
select pg_temp.as_user(:a);
select pg_temp.ok((select count(*) from public.payments_public where committee_id = current_setting('t.c')::uuid and for_date is not null) = 2, 'payments_public shows for_date');

-- ---------- notifications kind ----------
select pg_temp.as_admin_db();
insert into public.notifications (user_id, committee_id, kind) values (:a, current_setting('t.c')::uuid, 'pot_changed');
select pg_temp.ok((select count(*) from public.notifications where committee_id = current_setting('t.c')::uuid and kind = 'pot_changed') = 1, 'pot_changed notification kind allowed');
-- =====================================================================
-- Task 2: record daily instalments by day and by range
-- =====================================================================
-- daily committee: a (manager) 1 share, b 2 shares; every 10 days, first draw today + 9
-- periods: r1 (today, today + 9), r2 (today + 10, today + 19), r3 (today + 20, today + 29)
select pg_temp.as_user(:a);
select set_config('t.d', public.create_committee(p_name => 'দৈনিক ৩', p_installment => 100, p_cadence => 'every_n_days',
  p_cadence_value => 10, p_first_draw => current_setting('t.today')::date + 9, p_unpaid_rule => 'exclude',
  p_kisti_mode => 'daily', p_draw_amount => 3000)::text, false);
select public.add_shares((select id from public.committee_members where committee_id = current_setting('t.d')::uuid and user_id = :a), 1);
select set_config('t.dcode', (select join_code from public.committees where id = current_setting('t.d')::uuid), false);
select pg_temp.as_user(:b);
select set_config('t.dreq', public.request_join(current_setting('t.dcode'))::text, false);
select pg_temp.as_user(:a);
select public.respond_join_request(current_setting('t.dreq')::uuid, true, 2, null);
select pg_temp.ok(public.start_committee(current_setting('t.d')::uuid) = 3, 'task 2 daily committee started');
select set_config('t.dr1', (select id::text from public.rounds where committee_id = current_setting('t.d')::uuid and number = 1), false);
select set_config('t.dr2', (select id::text from public.rounds where committee_id = current_setting('t.d')::uuid and number = 2), false);
select set_config('t.dsa', (select s.id::text from public.shares s join public.committee_members m on m.id = s.member_id
  where s.committee_id = current_setting('t.d')::uuid and m.user_id = :a), false);
select set_config('t.dsb1', (select s.id::text from public.shares s join public.committee_members m on m.id = s.member_id
  where s.committee_id = current_setting('t.d')::uuid and m.user_id = :b order by s.id limit 1), false);
select set_config('t.dsb2', (select s.id::text from public.shares s join public.committee_members m on m.id = s.member_id
  where s.committee_id = current_setting('t.d')::uuid and m.user_id = :b order by s.id desc limit 1), false);

-- ---------- record_payment_days: range, skip paid days, one push ----------
select pg_temp.ok(public.record_payment_days(current_setting('t.dsb1')::uuid, current_setting('t.today')::date,
  current_setting('t.today')::date + 1, current_setting('t.today')::date, 'cash') = 2, 'range: 2 days written');
select pg_temp.ok((select count(*) from public.payments where share_id = current_setting('t.dsb1')::uuid
  and round_id = current_setting('t.dr1')::uuid and amount = 100 and recorded_by = :a) = 2, 'range: rows in round 1, amount = installment');
select pg_temp.as_admin_db();
select pg_temp.ok((select count(*) from public.notifications where user_id = :b and committee_id = current_setting('t.d')::uuid
  and kind = 'payment_recorded') = 1, 'range: one push for 2 days');
select pg_temp.ok((select data->>'amount' = '200' and data->>'days' = '2' and data->>'from_day' = current_setting('t.today')
  and data->>'to_day' = (current_setting('t.today')::date + 1)::text and data->>'committee_name' = 'দৈনিক ৩' and data ? 'label'
  from public.notifications where user_id = :b and committee_id = current_setting('t.d')::uuid and kind = 'payment_recorded'),
  'range: push data = committee_name, label, total amount, from_day, to_day, days');
select pg_temp.as_user(:a);
select pg_temp.ok(public.record_payment_days(current_setting('t.dsb1')::uuid, current_setting('t.today')::date,
  current_setting('t.today')::date + 2, current_setting('t.today')::date, 'cash') = 1, 'range again: only the new day written');
select pg_temp.as_admin_db();
select pg_temp.ok((select count(*) from public.notifications where user_id = :b and committee_id = current_setting('t.d')::uuid
  and kind = 'payment_recorded') = 2, 'range again: exactly one new push');
select pg_temp.as_user(:a);
select pg_temp.ok(public.record_payment_days(current_setting('t.dsb1')::uuid, current_setting('t.today')::date,
  current_setting('t.today')::date + 2, current_setting('t.today')::date, 'cash') = 0, 'all paid: nothing written');
select pg_temp.as_admin_db();
select pg_temp.ok((select count(*) from public.notifications where user_id = :b and committee_id = current_setting('t.d')::uuid
  and kind = 'payment_recorded') = 2, 'all paid: no push');

-- ---------- range across two periods ----------
select pg_temp.as_user(:a);
select pg_temp.ok(public.record_payment_days(current_setting('t.dsb2')::uuid, current_setting('t.today')::date + 9,
  current_setting('t.today')::date + 10, current_setting('t.today')::date, 'bkash', 'TX9', 'note') = 2, 'across periods: 2 days');
select pg_temp.ok((select round_id = current_setting('t.dr1')::uuid from public.payments where share_id = current_setting('t.dsb2')::uuid
  and for_date = current_setting('t.today')::date + 9) and (select round_id = current_setting('t.dr2')::uuid from public.payments
  where share_id = current_setting('t.dsb2')::uuid and for_date = current_setting('t.today')::date + 10), 'across periods: each row in its own round');
select pg_temp.ok((select bool_and(txn_id = 'TX9' and note = 'note' and method = 'bkash') from public.payments
  where share_id = current_setting('t.dsb2')::uuid), 'range rows carry txn, note, method');

-- ---------- record_day_bulk ----------
select pg_temp.ok(public.record_payment_days(current_setting('t.dsb1')::uuid, current_setting('t.today')::date + 5,
  current_setting('t.today')::date + 5, current_setting('t.today')::date, 'cash') = 1, 'one share already paid day + 5');
select pg_temp.as_admin_db();
select set_config('t.nb', (select count(*)::text from public.notifications where user_id = :b and committee_id = current_setting('t.d')::uuid), false);
select set_config('t.na', (select count(*)::text from public.notifications where user_id = :a and committee_id = current_setting('t.d')::uuid), false);
select pg_temp.as_user(:a);
select pg_temp.ok(public.record_day_bulk(current_setting('t.d')::uuid, current_setting('t.today')::date + 5,
  array[current_setting('t.dsa')::uuid, current_setting('t.dsb1')::uuid, current_setting('t.dsb2')::uuid],
  current_setting('t.today')::date, 'cash') = 2, 'bulk: 3 shares, 1 already paid -> 2');
select pg_temp.ok((select count(*) from public.payments where committee_id = current_setting('t.d')::uuid
  and for_date = current_setting('t.today')::date + 5 and round_id = current_setting('t.dr1')::uuid) = 3, 'bulk: all 3 shares paid for the day');
select pg_temp.as_admin_db();
select pg_temp.ok((select count(*) from public.notifications where user_id = :b and committee_id = current_setting('t.d')::uuid)
  = current_setting('t.nb')::int + 1, 'bulk: one push for the new share of b, none for the skipped one');
select pg_temp.ok((select count(*) from public.notifications where user_id = :a and committee_id = current_setting('t.d')::uuid)
  = current_setting('t.na')::int + 1, 'bulk: one push for a');
select pg_temp.ok((select data->>'days' = '1' and data->>'amount' = '100' and data->>'from_day' = (current_setting('t.today')::date + 5)::text
  from public.notifications where user_id = :a and committee_id = current_setting('t.d')::uuid and kind = 'payment_recorded'),
  'bulk: push data for one day');
select pg_temp.as_user(:a);
select pg_temp.ok(public.record_day_bulk(current_setting('t.d')::uuid, current_setting('t.today')::date + 5,
  array[current_setting('t.dsa')::uuid], current_setting('t.today')::date, 'cash') = 0, 'bulk again: 0');
select pg_temp.fails($$select public.record_day_bulk(current_setting('t.d')::uuid, current_setting('t.today')::date + 6,
  array[current_setting('t.sp')::uuid], current_setting('t.today')::date, 'cash')$$, 'NOT_MEMBER', 'bulk: share from other committee');

-- ---------- day range ----------
select pg_temp.fails($$select public.record_payment_days(current_setting('t.dsa')::uuid, current_setting('t.today')::date - 1,
  current_setting('t.today')::date, current_setting('t.today')::date, 'cash')$$, 'DAY_OUT_OF_RANGE', 'range: day before start');
select pg_temp.fails($$select public.record_payment_days(current_setting('t.dsa')::uuid, current_setting('t.today')::date + 29,
  current_setting('t.today')::date + 30, current_setting('t.today')::date, 'cash')$$, 'DAY_OUT_OF_RANGE', 'range: day after last draw');
select pg_temp.fails($$select public.record_payment_days(current_setting('t.dsa')::uuid, current_setting('t.today')::date + 2,
  current_setting('t.today')::date + 1, current_setting('t.today')::date, 'cash')$$, 'DAY_OUT_OF_RANGE', 'range: from after to');
select pg_temp.fails($$select public.record_day_bulk(current_setting('t.d')::uuid, current_setting('t.today')::date - 1,
  array[current_setting('t.dsa')::uuid], current_setting('t.today')::date, 'cash')$$, 'DAY_OUT_OF_RANGE', 'bulk: day before start');
select pg_temp.fails($$select public.record_day_bulk(current_setting('t.d')::uuid, current_setting('t.today')::date + 30,
  array[current_setting('t.dsa')::uuid], current_setting('t.today')::date, 'cash')$$, 'DAY_OUT_OF_RANGE', 'bulk: day after last draw');
select pg_temp.ok(public.record_payment_days(current_setting('t.dsa')::uuid, current_setting('t.today')::date + 29,
  current_setting('t.today')::date + 29, current_setting('t.today')::date, 'cash') = 1, 'last draw day is in range');

-- ---------- wrong kisti mode ----------
select pg_temp.fails($$select public.record_payment(current_setting('t.dr1')::uuid, current_setting('t.dsa')::uuid,
  current_setting('t.today')::date, 'cash')$$, 'WRONG_KISTI_MODE', 'daily: record_payment refused');
select pg_temp.fails($$select public.record_payments_bulk(current_setting('t.dr1')::uuid, array[current_setting('t.dsa')::uuid],
  current_setting('t.today')::date, 'cash')$$, 'WRONG_KISTI_MODE', 'daily: record_payments_bulk refused');
select pg_temp.fails($$select public.record_payment_days(current_setting('t.sp')::uuid, '2027-01-05', '2027-01-05', '2027-01-05', 'cash')$$,
  'WRONG_KISTI_MODE', 'per_draw: record_payment_days refused');
select pg_temp.fails($$select public.record_day_bulk(current_setting('t.cp')::uuid, '2027-01-05', array[current_setting('t.sp')::uuid], '2027-01-05', 'cash')$$,
  'WRONG_KISTI_MODE', 'per_draw: record_day_bulk refused');
select pg_temp.as_admin_db();
select pg_temp.ok((select count(*) from public.notifications where user_id = :a and committee_id = current_setting('t.cp')::uuid
  and kind = 'payment_recorded' and data ? 'round_number') = 1, 'per_draw: trigger push unchanged');

-- ---------- guards ----------
select pg_temp.as_user(:b);
select pg_temp.fails($$select public.record_payment_days(current_setting('t.dsb1')::uuid, current_setting('t.today')::date + 7,
  current_setting('t.today')::date + 7, current_setting('t.today')::date, 'cash')$$, 'NOT_MANAGER', 'member cannot record days');
select pg_temp.fails($$select public.record_day_bulk(current_setting('t.d')::uuid, current_setting('t.today')::date + 7,
  array[current_setting('t.dsb1')::uuid], current_setting('t.today')::date, 'cash')$$, 'NOT_MANAGER', 'member cannot bulk a day');
select pg_temp.as_user(:a);
select pg_temp.fails($$select public.record_payment_days(current_setting('t.dsa')::uuid, current_setting('t.today')::date + 7,
  current_setting('t.today')::date + 7, current_setting('t.today')::date, 'gold')$$, 'INVALID_METHOD', 'days: bad method');
select pg_temp.fails($$select public.record_day_bulk(current_setting('t.d')::uuid, current_setting('t.today')::date + 7,
  array[current_setting('t.dsa')::uuid], null, 'cash')$$, 'INVALID_DATE', 'bulk: null paid_on');

-- ---------- drawn period: new days allowed, delete refused ----------
select pg_temp.as_admin_db();
update public.rounds set status = 'drawn' where id = current_setting('t.dr1')::uuid;
select pg_temp.as_user(:a);
select pg_temp.ok(public.record_payment_days(current_setting('t.dsa')::uuid, current_setting('t.today')::date + 3,
  current_setting('t.today')::date + 3, current_setting('t.today')::date, 'cash') = 1, 'drawn period: new day can be written');
select pg_temp.fails($$select public.delete_payment((select id from public.payments where share_id = current_setting('t.dsa')::uuid
  and for_date = current_setting('t.today')::date + 3))$$, 'ROUND_DRAWN', 'drawn period: delete refused');

-- =====================================================================
-- Task 3: eligibility, collected/carry, pot change, date change, reminders
-- =====================================================================
-- daily committee E: a 1 share (ea), b 2 shares (eb1, eb2); 600 a day, draw 10000, every 10 days, first draw today + 9
-- periods: r1 (today, today + 9), r2 (today + 10, today + 19), r3 (today + 20, today + 29)
\set c '''00000000-0000-0000-0000-00000000000c'''
select pg_temp.new_user(:c, 'জামাল', '01912000333');
select pg_temp.as_user(:a);
select set_config('t.e', public.create_committee(p_name => 'দৈনিক ৪', p_installment => 600, p_cadence => 'every_n_days',
  p_cadence_value => 10, p_first_draw => current_setting('t.today')::date + 9, p_unpaid_rule => 'exclude',
  p_kisti_mode => 'daily', p_draw_amount => 10000)::text, false);
select public.add_shares((select id from public.committee_members where committee_id = current_setting('t.e')::uuid and user_id = :a), 1);
select set_config('t.ecode', (select join_code from public.committees where id = current_setting('t.e')::uuid), false);
select pg_temp.as_user(:b);
select set_config('t.ereq', public.request_join(current_setting('t.ecode'))::text, false);
select pg_temp.as_user(:a);
select public.respond_join_request(current_setting('t.ereq')::uuid, true, 2, null);
select pg_temp.ok(public.start_committee(current_setting('t.e')::uuid) = 3, 'task 3 daily committee started');
select set_config('t.er1', (select id::text from public.rounds where committee_id = current_setting('t.e')::uuid and number = 1), false);
select set_config('t.er2', (select id::text from public.rounds where committee_id = current_setting('t.e')::uuid and number = 2), false);
select set_config('t.er3', (select id::text from public.rounds where committee_id = current_setting('t.e')::uuid and number = 3), false);
select set_config('t.ea', (select s.id::text from public.shares s join public.committee_members m on m.id = s.member_id
  where s.committee_id = current_setting('t.e')::uuid and m.user_id = :a), false);
select set_config('t.eb1', (select s.id::text from public.shares s join public.committee_members m on m.id = s.member_id
  where s.committee_id = current_setting('t.e')::uuid and m.user_id = :b order by s.id limit 1), false);
select set_config('t.eb2', (select s.id::text from public.shares s join public.committee_members m on m.id = s.member_id
  where s.committee_id = current_setting('t.e')::uuid and m.user_id = :b order by s.id desc limit 1), false);
-- ea: all 10 days of r1; eb1: 9 days (draw day missing); eb2: day 1 only. 20 days x 600 = 12000
select pg_temp.ok(public.record_payment_days(current_setting('t.ea')::uuid, current_setting('t.today')::date,
  current_setting('t.today')::date + 9, current_setting('t.today')::date, 'cash') = 10, 'ea paid the whole period');
select pg_temp.ok(public.record_payment_days(current_setting('t.eb1')::uuid, current_setting('t.today')::date,
  current_setting('t.today')::date + 8, current_setting('t.today')::date, 'cash') = 9, 'eb1 paid all but the draw day');
select pg_temp.ok(public.record_payment_days(current_setting('t.eb2')::uuid, current_setting('t.today')::date,
  current_setting('t.today')::date, current_setting('t.today')::date, 'cash') = 1, 'eb2 paid one day');

-- ---------- eligibility: exclude ----------
select pg_temp.as_admin_db();
select pg_temp.ok(public._eligible_shares(current_setting('t.er1')::uuid) = array[current_setting('t.ea')::uuid], 'exclude: only the fully paid share is eligible');
select pg_temp.as_user(:b);
select pg_temp.ok((select count(*) from pg_proc where proname = 'draw_preview' and pronamespace = 'public'::regnamespace) = 1, 'one draw_preview');
select pg_temp.ok((select eligible and not unpaid and unpaid_days = 0 from public.draw_preview(current_setting('t.er1')::uuid)
  where share_id = current_setting('t.ea')::uuid), 'preview: ea eligible, 0 days');
select pg_temp.ok((select not eligible and unpaid and unpaid_days = 1 from public.draw_preview(current_setting('t.er1')::uuid)
  where share_id = current_setting('t.eb1')::uuid), 'preview: eb1 not eligible, 1 day unpaid');
select pg_temp.ok((select not eligible and unpaid and unpaid_days = 9 from public.draw_preview(current_setting('t.er1')::uuid)
  where share_id = current_setting('t.eb2')::uuid), 'preview: eb2 not eligible, 9 days unpaid');

-- ---------- eligibility: warn ----------
select pg_temp.as_admin_db();
update public.committees set unpaid_rule = 'warn' where id = current_setting('t.e')::uuid;
select pg_temp.ok(cardinality(public._eligible_shares(current_setting('t.er1')::uuid)) = 3, 'warn: every share eligible');
select pg_temp.as_user(:b);
select pg_temp.ok((select eligible and unpaid and unpaid_days = 1 from public.draw_preview(current_setting('t.er1')::uuid)
  where share_id = current_setting('t.eb1')::uuid), 'warn preview: eb1 eligible, marked unpaid, 1 day');
select pg_temp.as_admin_db();
update public.committees set unpaid_rule = 'exclude' where id = current_setting('t.e')::uuid;

-- ---------- round_collected ----------
select pg_temp.as_user(:b);
select pg_temp.ok((select collected = 12000 and carry = 0 and pot = 10000 from public.round_collected(current_setting('t.er1')::uuid)), 'r1: collected 12000, carry 0, pot 10000');
select pg_temp.ok((select collected = 2000 and carry = 2000 and pot = 10000 from public.round_collected(current_setting('t.er2')::uuid)), 'r2: carry 2000 from r1');
select pg_temp.as_user(:c);
select pg_temp.fails($$select * from public.round_collected(current_setting('t.er1')::uuid)$$, 'NOT_MEMBER', 'round_collected: non-member refused');
select pg_temp.as_user(:a);
select pg_temp.ok((select collected = 5000 and carry = 0 and pot = 15000 from public.round_collected(current_setting('t.rp')::uuid)), 'per_draw: collected = round payments, carry 0');

-- ---------- reminders ----------
select pg_temp.as_admin_db();
select set_config('t.rem', (select count(*)::text from public.notifications where committee_id = current_setting('t.e')::uuid and kind = 'reminder_due'), false);
select public._send_reminders(current_setting('t.today')::date + 7);
select pg_temp.ok((select count(*) from public.notifications where committee_id = current_setting('t.e')::uuid and kind = 'reminder_due')
  = current_setting('t.rem')::int, 'daily: no reminder two days before the draw');
select public._send_reminders(current_setting('t.today')::date + 8);
select pg_temp.ok((select count(*) from public.notifications where committee_id = current_setting('t.e')::uuid and kind = 'reminder_due')
  = current_setting('t.rem')::int + 1, 'day before draw: one reminder (future draw day not counted)');
select pg_temp.ok((select user_id = :b and data->>'days' = '8' and data->>'label' = (select label from public.shares where id = current_setting('t.eb2')::uuid)
  and data->>'round_number' = '1' from public.notifications where committee_id = current_setting('t.e')::uuid and kind = 'reminder_due'),
  'day before draw: eb2 reminded with 8 days');
select public._send_reminders(current_setting('t.today')::date + 9);
select pg_temp.ok((select count(*) from public.notifications where committee_id = current_setting('t.e')::uuid and kind = 'reminder_due')
  = current_setting('t.rem')::int + 3, 'draw day: eb1 and eb2 reminded');
select pg_temp.ok((select data->>'days' = '1' from public.notifications where committee_id = current_setting('t.e')::uuid and kind = 'reminder_due'
  and data->>'label' = (select label from public.shares where id = current_setting('t.eb1')::uuid)), 'draw day: eb1 has 1 day');
select pg_temp.ok((select count(*) from public.notifications where committee_id = current_setting('t.e')::uuid and kind = 'draw_today') = 2, 'draw day: draw_today unchanged');

-- ---------- set_round_pot ----------
select set_config('t.npot', (select count(*)::text from public.notifications where committee_id = current_setting('t.e')::uuid and kind = 'pot_changed'), false);
select pg_temp.as_user(:a);
select public.set_round_pot(current_setting('t.er2')::uuid, 9000);
select pg_temp.ok((select pot = 9000 from public.rounds where id = current_setting('t.er2')::uuid), 'set_round_pot: pot 9000');
select pg_temp.ok((select pot = 9000 from public.round_collected(current_setting('t.er2')::uuid)), 'round_collected shows the new pot');
select pg_temp.as_admin_db();
select pg_temp.ok((select count(*) from public.notifications where committee_id = current_setting('t.e')::uuid and kind = 'pot_changed')
  = current_setting('t.npot')::int + 2, 'pot_changed sent to a and b');
select pg_temp.ok((select bool_and(data->>'pot' = '9000' and data->>'round_number' = '2' and data->>'committee_name' = 'দৈনিক ৪')
  from public.notifications where committee_id = current_setting('t.e')::uuid and kind = 'pot_changed'), 'pot_changed data');
select pg_temp.as_user(:a);
select pg_temp.fails($$select public.set_round_pot(current_setting('t.er2')::uuid, 0)$$, 'INVALID_AMOUNT', 'set_round_pot: 0 refused');
select pg_temp.fails($$select public.set_round_pot(current_setting('t.rp')::uuid, 9000)$$, 'WRONG_KISTI_MODE', 'set_round_pot: per_draw refused');
select pg_temp.as_user(:b);
select pg_temp.fails($$select public.set_round_pot(current_setting('t.er2')::uuid, 9000)$$, 'NOT_MANAGER', 'set_round_pot: member refused');

-- ---------- set_round_date: re-assign days, no log, no push ----------
select pg_temp.as_admin_db();
update public.payments set updated_at = '2020-01-01 00:00+00' where committee_id = current_setting('t.e')::uuid;
select set_config('t.plog', (select count(*)::text from public.payment_log where committee_id = current_setting('t.e')::uuid), false);
select set_config('t.nn', (select count(*)::text from public.notifications where committee_id = current_setting('t.e')::uuid and kind <> 'date_changed'), false);
select pg_temp.as_user(:a);
select public.set_round_date(current_setting('t.er1')::uuid, current_setting('t.today')::date + 7);
select pg_temp.ok((select count(*) = 3 and bool_and(round_id = current_setting('t.er2')::uuid) from public.payments
  where committee_id = current_setting('t.e')::uuid and for_date in (current_setting('t.today')::date + 8, current_setting('t.today')::date + 9)),
  'r1 two days earlier: its last 2 days move to r2');
select pg_temp.ok((select count(*) = 17 and bool_and(round_id = current_setting('t.er1')::uuid) from public.payments
  where committee_id = current_setting('t.e')::uuid and for_date <= current_setting('t.today')::date + 7), 'earlier days stay in r1');
select pg_temp.as_admin_db();
select pg_temp.ok((select count(*) from public.payment_log where committee_id = current_setting('t.e')::uuid) = current_setting('t.plog')::int, 'moving days writes no payment_log');
select pg_temp.ok((select count(*) from public.notifications where committee_id = current_setting('t.e')::uuid and kind <> 'date_changed')
  = current_setting('t.nn')::int, 'moving days sends no other push');
select pg_temp.ok((select bool_and(updated_at = '2020-01-01 00:00+00') from public.payments where committee_id = current_setting('t.e')::uuid), 'moving days keeps updated_at');
select pg_temp.as_user(:a);
select public.set_round_date(current_setting('t.er1')::uuid, current_setting('t.today')::date + 9);
select pg_temp.ok((select count(*) = 20 and bool_and(round_id = current_setting('t.er1')::uuid) from public.payments
  where committee_id = current_setting('t.e')::uuid and for_date <= current_setting('t.today')::date + 9), 'r1 back: days return to r1');
select pg_temp.ok(public.record_payment_days(current_setting('t.ea')::uuid, current_setting('t.today')::date + 10,
  current_setting('t.today')::date + 11, current_setting('t.today')::date, 'cash') = 2, 'ea paid 2 days of r2');
select public.set_round_date(current_setting('t.er1')::uuid, current_setting('t.today')::date + 11);
select pg_temp.ok((select count(*) = 2 and bool_and(round_id = current_setting('t.er1')::uuid) from public.payments
  where committee_id = current_setting('t.e')::uuid and for_date in (current_setting('t.today')::date + 10, current_setting('t.today')::date + 11)),
  'r1 two days later: first 2 days of r2 move to r1');
select public.set_round_date(current_setting('t.er1')::uuid, current_setting('t.today')::date + 9);
select pg_temp.ok((select count(*) = 2 and bool_and(round_id = current_setting('t.er2')::uuid) from public.payments
  where committee_id = current_setting('t.e')::uuid and for_date > current_setting('t.today')::date + 9), 'r1 back: r2 days return to r2');

-- ---------- set_round_date: order ----------
select pg_temp.fails($$select public.set_round_date(current_setting('t.er1')::uuid, current_setting('t.today')::date - 1)$$, 'DATE_OUT_OF_ORDER', 'date before today');
select pg_temp.fails($$select public.set_round_date(current_setting('t.er1')::uuid, current_setting('t.today')::date + 19)$$, 'DATE_OUT_OF_ORDER', 'date on the next draw day');
select pg_temp.fails($$select public.set_round_date(current_setting('t.er1')::uuid, current_setting('t.today')::date + 25)$$, 'DATE_OUT_OF_ORDER', 'date after the next draw');
select pg_temp.fails($$select public.set_round_date(current_setting('t.er2')::uuid, current_setting('t.today')::date + 9)$$, 'DATE_OUT_OF_ORDER', 'date on the previous draw day');
select pg_temp.ok(public.record_payment_days(current_setting('t.ea')::uuid, current_setting('t.today')::date + 28,
  current_setting('t.today')::date + 28, current_setting('t.today')::date, 'cash') = 1, 'ea paid day + 28');
select pg_temp.fails($$select public.set_round_date(current_setting('t.er3')::uuid, current_setting('t.today')::date + 27)$$, 'DATE_OUT_OF_ORDER', 'last draw cannot move before a paid day');
select pg_temp.ok((select scheduled_date = current_setting('t.today')::date + 29 from public.rounds where id = current_setting('t.er3')::uuid), 'refused date change kept the date');

-- ---------- drawn period never moves ----------
select pg_temp.as_admin_db();
update public.rounds set status = 'drawn' where id = current_setting('t.er1')::uuid;
select set_config('t.r1rows', (select string_agg(id::text, ',' order by id) from public.payments where round_id = current_setting('t.er1')::uuid), false);
select pg_temp.as_user(:a);
select public.set_round_date(current_setting('t.er2')::uuid, current_setting('t.today')::date + 10);
select pg_temp.ok((select string_agg(id::text, ',' order by id) from public.payments where round_id = current_setting('t.er1')::uuid)
  = current_setting('t.r1rows'), 'drawn r1 rows unchanged');
select pg_temp.ok((select round_id = current_setting('t.er3')::uuid from public.payments where share_id = current_setting('t.ea')::uuid
  and for_date = current_setting('t.today')::date + 11), 'r2 earlier: day + 11 moves to r3');
select pg_temp.ok((select round_id = current_setting('t.er2')::uuid from public.payments where share_id = current_setting('t.ea')::uuid
  and for_date = current_setting('t.today')::date + 10), 'r2 earlier: day + 10 stays in r2');
select pg_temp.fails($$select public.set_round_pot(current_setting('t.er1')::uuid, 5000)$$, 'ROUND_DRAWN', 'set_round_pot: drawn round refused');
select pg_temp.fails($$select public.set_round_date(current_setting('t.er1')::uuid, current_setting('t.today')::date + 5)$$, 'ROUND_DRAWN', 'set_round_date: drawn round refused');

-- ---------- per_draw unchanged ----------
select pg_temp.ok((select bool_and(unpaid_days in (0, 1)) and bool_and((unpaid_days = 0) = not unpaid)
  and bool_or(unpaid_days = 0) and bool_or(unpaid_days = 1) from public.draw_preview(current_setting('t.rp')::uuid)), 'per_draw preview: unpaid_days 0 or 1');
select pg_temp.ok((select unpaid_days = 0 from public.draw_preview(current_setting('t.rp')::uuid) where share_id = current_setting('t.sp')::uuid), 'per_draw preview: paid share 0');
select public.set_round_date(current_setting('t.rp')::uuid, '2026-01-01');
select pg_temp.ok((select scheduled_date = '2026-01-01' from public.rounds where id = current_setting('t.rp')::uuid), 'per_draw set_round_date as before (past date allowed)');
rollback;
