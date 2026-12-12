\ir _helpers.sql
\set a '''00000000-0000-0000-0000-00000000000a'''
\set b '''00000000-0000-0000-0000-00000000000b'''
\set d '''00000000-0000-0000-0000-00000000000d'''
\set e '''00000000-0000-0000-0000-00000000000e'''
\set f '''00000000-0000-0000-0000-00000000000f'''
select pg_temp.new_user(:a, 'করিম', '01712345678');
select pg_temp.new_user(:b, 'রহিম', '01812990011');
select pg_temp.new_user(:d, 'বাইরের', '01612345678');
select pg_temp.new_user(:e, 'এ', '01512345671');
select pg_temp.new_user(:f, 'এফ', '01512345672');

-- n(user, kind, committee) = number of notifications (read as the db owner)
create function pg_temp.n(p_user uuid, p_kind text) returns bigint language sql as $$
  select count(*) from public.notifications where user_id = p_user and kind = p_kind $$;

-- ---------- join flow ----------
select pg_temp.as_user(:a);
select set_config('t.c', public.create_committee('মাসিক ৫০০০', 5000, 'monthly_day', 10, '2027-01-10', 'exclude')::text, false);
select set_config('t.ma', (select id::text from public.committee_members where committee_id = current_setting('t.c')::uuid and user_id = :a), false);
select public.add_shares(current_setting('t.ma')::uuid, 2);
select set_config('t.code', (select join_code from public.committees where id = current_setting('t.c')::uuid), false);
select set_config('t.off', public.add_offline_member(current_setting('t.c')::uuid, 'অফলাইন', null, 1)::text, false);
select pg_temp.as_user(:b); select set_config('t.rb', public.request_join(current_setting('t.code'))::text, false);
select pg_temp.as_user(:e); select set_config('t.re', public.request_join(current_setting('t.code'))::text, false);
select pg_temp.as_user(:f); select set_config('t.rf', public.request_join(current_setting('t.code'))::text, false);
select pg_temp.as_admin_db();
select pg_temp.ok(pg_temp.n(:a, 'join_request') = 3, 'join_request: manager got 3');
select pg_temp.ok(pg_temp.n(:b, 'join_request') = 0, 'join_request: requester got none');
select pg_temp.ok((select data->>'committee_name' = 'মাসিক ৫০০০' from public.notifications where user_id = :a and kind = 'join_request' limit 1), 'join_request data has committee_name');
select pg_temp.as_user(:a);
select public.respond_join_request(current_setting('t.rb')::uuid, true, 1, null);
select public.respond_join_request(current_setting('t.re')::uuid, true, 1, null);
select public.respond_join_request(current_setting('t.rf')::uuid, false, 0, null);
select pg_temp.as_admin_db();
select pg_temp.ok(pg_temp.n(:b, 'join_approved') = 1 and pg_temp.n(:e, 'join_approved') = 1, 'join_approved to requesters');
select pg_temp.ok(pg_temp.n(:f, 'join_rejected') = 1 and pg_temp.n(:f, 'join_approved') = 0, 'join_rejected to requester');
select pg_temp.ok(pg_temp.n(:a, 'join_approved') = 0, 'join_approved: manager got none');

select set_config('t.mb', (select id::text from public.committee_members where committee_id = current_setting('t.c')::uuid and user_id = :b), false);
select set_config('t.me', (select id::text from public.committee_members where committee_id = current_setting('t.c')::uuid and user_id = :e), false);
select set_config('t.s1', (select id::text from public.shares where committee_id = current_setting('t.c')::uuid and label = 'করিম-১'), false);
select set_config('t.sb', (select id::text from public.shares where member_id = current_setting('t.mb')::uuid limit 1), false);
select set_config('t.se', (select id::text from public.shares where member_id = current_setting('t.me')::uuid limit 1), false);
select set_config('t.so', (select id::text from public.shares where member_id = current_setting('t.off')::uuid limit 1), false);

-- ---------- start, date change ----------
select pg_temp.as_user(:a);
select public.start_committee(current_setting('t.c')::uuid);
select set_config('t.r1', (select id::text from public.rounds where committee_id = current_setting('t.c')::uuid and number = 1), false);
select set_config('t.r2', (select id::text from public.rounds where committee_id = current_setting('t.c')::uuid and number = 2), false);
select public.set_round_date(current_setting('t.r2')::uuid, '2030-02-01');
select pg_temp.as_admin_db();
select pg_temp.ok(pg_temp.n(:a, 'date_changed') = 1 and pg_temp.n(:b, 'date_changed') = 1 and pg_temp.n(:e, 'date_changed') = 1, 'date_changed to all approved users');
select pg_temp.ok(pg_temp.n(:d, 'date_changed') = 0 and pg_temp.n(:f, 'date_changed') = 0, 'date_changed not to outsiders / rejected');
select pg_temp.ok((select data->>'scheduled_date' = '2030-02-01' and data->>'round_number' = '2' from public.notifications where kind = 'date_changed' and user_id = :b), 'date_changed data');

-- ---------- reminders ----------
-- round 1 is dated today: b pays, a and e (and offline) do not
update public.rounds set scheduled_date = (now() at time zone 'Asia/Dhaka')::date where id = current_setting('t.r1')::uuid;
delete from public.notifications where kind = 'date_changed';
select pg_temp.as_user(:a);
select public.record_payment(current_setting('t.r1')::uuid, current_setting('t.sb')::uuid, '2027-01-05', 'cash');
select pg_temp.as_admin_db();
select pg_temp.ok(pg_temp.n(:b, 'payment_recorded') = 1 and pg_temp.n(:a, 'payment_recorded') = 0 and pg_temp.n(:e, 'payment_recorded') = 0, 'payment_recorded to share owner only');
select pg_temp.ok((select data->>'label' = (select label from public.shares where id = current_setting('t.sb')::uuid) and (data->>'amount')::int = 5000 from public.notifications where committee_id = current_setting('t.c')::uuid and kind = 'payment_recorded'), 'payment_recorded data');
select public._send_reminders((now() at time zone 'Asia/Dhaka')::date);
select pg_temp.ok(pg_temp.n(:a, 'reminder_due') = 2 and pg_temp.n(:e, 'reminder_due') = 1, 'reminder_due to unpaid owners (day of)');
select pg_temp.ok(pg_temp.n(:b, 'reminder_due') = 0, 'reminder_due not to payer');
select pg_temp.ok(pg_temp.n(:a, 'draw_today') = 1 and pg_temp.n(:b, 'draw_today') = 1 and pg_temp.n(:e, 'draw_today') = 1, 'draw_today to all');
select pg_temp.ok(pg_temp.n(:d, 'draw_today') = 0 and pg_temp.n(:f, 'draw_today') = 0, 'draw_today not to outsiders');
delete from public.notifications where kind in ('reminder_due', 'draw_today');
-- two days before round 1
select public._send_reminders((now() at time zone 'Asia/Dhaka')::date - 2);
select pg_temp.ok(pg_temp.n(:a, 'reminder_due') = 2 and pg_temp.n(:e, 'reminder_due') = 1 and pg_temp.n(:b, 'reminder_due') = 0, 'reminder_due 2 days before');
select pg_temp.ok((select count(*) = 0 from public.notifications where committee_id = current_setting('t.c')::uuid and kind = 'draw_today'), '2 days before: no draw_today');
delete from public.notifications where kind = 'reminder_due';
-- blocked committee is skipped
update public.committees set is_blocked = true where id = current_setting('t.c')::uuid;
select public._send_reminders((now() at time zone 'Asia/Dhaka')::date);
select pg_temp.ok((select count(*) = 0 from public.notifications where committee_id = current_setting('t.c')::uuid and kind in ('reminder_due', 'draw_today')), 'blocked committee: no reminders');
update public.committees set is_blocked = false where id = current_setting('t.c')::uuid;
select pg_temp.as_user(:a);
select pg_temp.fails($$select public._send_reminders(current_date)$$, 'permission denied', 'authenticated cannot call _send_reminders');

-- ---------- draw: a (s1) pays; e does not -> excluded ----------
select public.record_payment(current_setting('t.r1')::uuid, current_setting('t.s1')::uuid, '2027-01-05', 'cash');
select public.record_payment(current_setting('t.r1')::uuid, (select id from public.shares where member_id = current_setting('t.ma')::uuid and id <> current_setting('t.s1')::uuid), '2027-01-05', 'cash');
select public.record_payment(current_setting('t.r1')::uuid, current_setting('t.so')::uuid, '2027-01-05', 'cash');
select set_config('t.w1', public.draw_round(current_setting('t.r1')::uuid)::text, false);
select pg_temp.as_admin_db();
select pg_temp.ok(pg_temp.n(:a, 'draw_result') = 1 and pg_temp.n(:b, 'draw_result') = 1 and pg_temp.n(:e, 'draw_result') = 1, 'draw_result to all approved');
select pg_temp.ok(pg_temp.n(:d, 'draw_result') = 0 and pg_temp.n(:f, 'draw_result') = 0, 'draw_result not to outsiders');
select pg_temp.ok((select (data->>'pot')::int > 0 and data->>'round_number' = '1' and data->>'label' is not null from public.notifications where kind = 'draw_result' and user_id = :a), 'draw_result data');
select pg_temp.ok(pg_temp.n(:e, 'draw_excluded') = 1, 'draw_excluded to unpaid owner');
select pg_temp.ok(pg_temp.n(:a, 'draw_excluded') = 0 and pg_temp.n(:b, 'draw_excluded') = 0, 'draw_excluded not to eligible owners');
select pg_temp.ok((select count(*) = 1 from public.notifications where committee_id = current_setting('t.c')::uuid and kind = 'draw_excluded'), 'draw_excluded only one (offline owner gets nothing)');
select pg_temp.ok((select count(*) = 0 from public.notifications where user_id is null), 'no notification without a user');

-- ---------- payout ----------
select pg_temp.as_user(:a);
select public.mark_payout(current_setting('t.r1')::uuid, 'cash', '2027-01-06');
select pg_temp.as_admin_db();
-- the winner is random: an offline winner (user_id null) must get nothing
select pg_temp.ok((select count(*) = (select count(user_id) from public.committee_members where id = (select winner_member_id from public.rounds where id = current_setting('t.r1')::uuid))
  and coalesce(bool_and(user_id = (select user_id from public.committee_members where id = (select winner_member_id from public.rounds where id = current_setting('t.r1')::uuid))), true)
  from public.notifications where committee_id = current_setting('t.c')::uuid and kind = 'payout_given'), 'payout_given to the winner (none if offline)');

-- ---------- cancel ----------
select pg_temp.as_user(:a);
select public.cancel_draw(current_setting('t.r1')::uuid, 'ভুল');
select pg_temp.as_admin_db();
select pg_temp.ok(pg_temp.n(:a, 'draw_cancelled') = 1 and pg_temp.n(:b, 'draw_cancelled') = 1 and pg_temp.n(:e, 'draw_cancelled') = 1, 'draw_cancelled to all');
select pg_temp.ok((select data->>'reason' = 'ভুল' from public.notifications where kind = 'draw_cancelled' and user_id = :b), 'draw_cancelled data reason');

-- ---------- manager change ----------
select public.admin_set_manager(current_setting('t.c')::uuid, current_setting('t.mb')::uuid);
select pg_temp.ok(pg_temp.n(:a, 'manager_changed') = 1 and pg_temp.n(:b, 'manager_changed') = 1 and pg_temp.n(:e, 'manager_changed') = 1, 'manager_changed to all');
select pg_temp.ok(pg_temp.n(:d, 'manager_changed') = 0, 'manager_changed not to outsider');

-- ---------- visibility + mark read ----------
select pg_temp.as_user(:b);
select pg_temp.ok((select count(*) > 0 and bool_and(user_id = :b) from public.notifications), 'user sees only own notifications');
select set_config('t.nb', (select id::text from public.notifications where user_id = :b limit 1), false);
select pg_temp.as_user(:e);
select set_config('t.ne', (select id::text from public.notifications where user_id = :e limit 1), false);
select pg_temp.fails($$insert into public.notifications (user_id, kind) values (auth.uid(), 'draw_today')$$, 'permission denied', 'no direct insert');
select pg_temp.ok((select count(*) = 0 from public.notifications where id = current_setting('t.nb')::uuid), 'cannot see another user notification');
select public.mark_notifications_read(array[current_setting('t.nb')::uuid, current_setting('t.ne')::uuid]);
select pg_temp.ok((select read_at is not null from public.notifications where id = current_setting('t.ne')::uuid), 'own marked read');
select pg_temp.as_admin_db();
select pg_temp.ok((select read_at is null from public.notifications where id = current_setting('t.nb')::uuid), 'other user notification untouched');
select pg_temp.as_admin_db();
select pg_temp.fails($$select public.mark_notifications_read(array[]::uuid[])$$, 'NOT_AUTH', 'mark read needs auth');

-- ---------- device token ----------
select pg_temp.as_user(:a);
select public.register_device_token('tok-aaaaaaaaaaaaaaaaaaaaaaaa', 'android', '1.0');
select pg_temp.ok((select user_id = :a from public.device_tokens where token = 'tok-aaaaaaaaaaaaaaaaaaaaaaaa'), 'token registered');
select pg_temp.as_user(:b);
select public.register_device_token('tok-aaaaaaaaaaaaaaaaaaaaaaaa', 'android', '1.1');
select pg_temp.ok((select count(*) = 1 and bool_and(user_id = :b and app_version = '1.1') from public.device_tokens where token = 'tok-aaaaaaaaaaaaaaaaaaaaaaaa'), 'token reassigned to new user');
select pg_temp.as_admin_db();
select pg_temp.fails($$select public.register_device_token('x', 'android', null)$$, 'NOT_AUTH', 'register needs auth');

-- ---------- a failing notification never blocks the money operation ----------
select pg_temp.as_admin_db();
select set_config('t.cnt', (select count(*)::text from public.notifications), false);
alter table public.notifications add constraint tmp_fail check (false) not valid;
select pg_temp.as_user(:b);
select public.record_payment(current_setting('t.r2')::uuid, current_setting('t.s1')::uuid, '2027-01-05', 'cash');
select pg_temp.as_admin_db();
select pg_temp.ok((select count(*) = 1 from public.payments where round_id = current_setting('t.r2')::uuid and share_id = current_setting('t.s1')::uuid), 'payment saved although notification insert fails');
update public.rounds set scheduled_date = (now() at time zone 'Asia/Dhaka')::date where id = current_setting('t.r2')::uuid;
select pg_temp.as_user(:b);
select pg_temp.ok(public.draw_round(current_setting('t.r1')::uuid) is not null, 'draw succeeds although notification insert fails');
select pg_temp.as_admin_db();
select pg_temp.ok((select status = 'drawn' from public.rounds where id = current_setting('t.r1')::uuid), 'round drawn despite notification failure');
select pg_temp.ok((select count(*)::text = current_setting('t.cnt') from public.notifications), 'no notification rows were added');
alter table public.notifications drop constraint tmp_fail;

rollback;
