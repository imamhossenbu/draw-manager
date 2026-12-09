\ir _helpers.sql
\set a '''00000000-0000-0000-0000-00000000000a'''
\set b '''00000000-0000-0000-0000-00000000000b'''
\set c '''00000000-0000-0000-0000-00000000000c'''
\set d '''00000000-0000-0000-0000-00000000000d'''
select pg_temp.new_user(:a, 'করিম', '01712345678');
select pg_temp.new_user(:b, 'রহিম', '01812990011');
select pg_temp.new_user(:c, 'সালমা', '01912345678');
select pg_temp.new_user(:d, 'বাইরের', '01612345678');

-- ---------- setup: a manager (1 share), c approved (1 share), b pending, d outsider ----------
select pg_temp.as_user(:a);
select set_config('t.c', public.create_committee('মাসিক ৫০০০', 5000, 'monthly_day', 10, '2027-01-10', 'exclude')::text, false);
select set_config('t.code', (select join_code from public.committees where id = current_setting('t.c')::uuid), false);
select set_config('t.ma', (select id::text from public.committee_members where committee_id = current_setting('t.c')::uuid and user_id = :a), false);
select public.add_shares(current_setting('t.ma')::uuid, 1);
select pg_temp.as_user(:c); select set_config('t.creq', public.request_join(current_setting('t.code'))::text, false);
select pg_temp.as_user(:b); select public.request_join(current_setting('t.code'));
select pg_temp.as_user(:a);
select public.respond_join_request(current_setting('t.creq')::uuid, true, 1, null);
select public.start_committee(current_setting('t.c')::uuid);
select set_config('t.r1', (select id::text from public.rounds where committee_id = current_setting('t.c')::uuid and number = 1), false);
select set_config('t.s1', (select id::text from public.shares where member_id = current_setting('t.ma')::uuid limit 1), false);
select set_config('t.s2', (select s.id::text from public.shares s join public.committee_members m on m.id = s.member_id where m.user_id = :c), false);
select public.record_payment(current_setting('t.r1')::uuid, current_setting('t.s1')::uuid, '2027-01-05', 'bkash', 'TXN-A', 'note-a');
select public.record_payment(current_setting('t.r1')::uuid, current_setting('t.s2')::uuid, '2027-01-05', 'bkash', 'TXN-C', 'note-c');
select pg_temp.as_admin_db();

-- ---------- RLS on everywhere ----------
select pg_temp.ok((select count(*) from pg_tables where schemaname = 'public' and not rowsecurity) = 0, 'RLS enabled on every public table');
select pg_temp.ok(exists (select 1 from pg_tables where schemaname = 'public' and tablename = 'activity_log'), 'activity_log exists');

-- ---------- d: outsider sees nothing ----------
select pg_temp.as_user(:d);
select pg_temp.ok((select count(*) from public.committees) = 0, 'd: 0 committees');
select pg_temp.ok((select count(*) from public.committee_members) = 0, 'd: 0 committee_members');
select pg_temp.ok((select count(*) from public.shares) = 0, 'd: 0 shares');
select pg_temp.ok((select count(*) from public.rounds) = 0, 'd: 0 rounds');
select pg_temp.ok((select count(*) from public.payments) = 0, 'd: 0 payments');
select pg_temp.ok((select count(*) from public.payments_public) = 0, 'd: 0 payments_public');
select pg_temp.ok((select count(*) from public.payment_log) = 0, 'd: 0 payment_log');
select pg_temp.ok((select count(*) from public.cancelled_draws) = 0, 'd: 0 cancelled_draws');
select pg_temp.ok((select count(*) from public.share_transfers) = 0, 'd: 0 share_transfers');
select pg_temp.ok((select count(*) from public.activity_log) = 0, 'd: 0 activity_log');
select pg_temp.ok((select count(*) from public.member_profiles where id <> :d) = 0, 'd: no other profiles via member_profiles');

-- ---------- b: pending ----------
select pg_temp.as_user(:b);
select pg_temp.ok((select count(*) from public.committees) = 1, 'b: sees the committee row (pending screen)');
select pg_temp.ok((select count(*) from public.committee_members) = 1 and (select user_id = :b from public.committee_members), 'b: only own committee_members row');
select pg_temp.ok((select count(*) from public.shares) = 0, 'b: 0 shares');
select pg_temp.ok((select count(*) from public.rounds) = 0, 'b: 0 rounds');
select pg_temp.ok((select count(*) from public.payments) = 0, 'b: 0 payments');
select pg_temp.ok((select count(*) from public.payments_public) = 0, 'b: 0 payments_public');
select pg_temp.ok((select count(*) from public.payment_log) = 0, 'b: 0 payment_log');
select pg_temp.ok((select count(*) from public.cancelled_draws) = 0, 'b: 0 cancelled_draws');
select pg_temp.ok((select count(*) from public.share_transfers) = 0, 'b: 0 share_transfers');
select pg_temp.ok((select count(*) from public.activity_log) = 0, 'b: 0 activity_log');
select pg_temp.ok((select count(*) from public.member_profiles where id <> :b) = 0, 'b: no other profiles via member_profiles');

-- ---------- c: approved member ----------
select pg_temp.as_user(:c);
select pg_temp.ok((select count(*) from public.payments) = 1 and (select share_id::text = current_setting('t.s2') from public.payments), 'c: payments shows only own share row');
select pg_temp.ok((select count(*) from public.payments where share_id = current_setting('t.s1')::uuid) = 0, 'c: cannot see a''s payment in base table');
select pg_temp.ok((select count(*) from public.payments_public) = 2, 'c: payments_public shows all');
select pg_temp.ok((select count(*) from information_schema.columns where table_schema = 'public' and table_name = 'payments_public' and column_name in ('txn_id', 'note')) = 0, 'payments_public has no txn_id/note');
select pg_temp.ok((select count(*) from public.profiles) = 1, 'c: profiles shows only own');
select pg_temp.ok((select count(*) from public.profiles where phone like '%1712345678') = 0, 'c: cannot see a''s phone in profiles');
select pg_temp.ok((select count(*) from public.member_profiles) = 2, 'c: member_profiles = a, c; b pending hidden');
select pg_temp.ok((select full_name from public.member_profiles where id = :a) = 'করিম', 'c: sees a''s name via member_profiles');
select pg_temp.ok((select count(*) from information_schema.columns where table_schema = 'public' and table_name = 'member_profiles' and column_name not in ('id', 'full_name', 'avatar_url')) = 0, 'member_profiles columns limited');
select pg_temp.ok((select count(*) from public.committees) = 1 and (select count(*) from public.rounds) > 0 and (select count(*) from public.shares) = 2, 'c: sees committee, rounds, shares');
select pg_temp.ok((select count(*) from public.activity_log) = 0, 'c: 0 activity_log');

-- ---------- direct writes denied ----------
select pg_temp.fails($$insert into public.rounds (committee_id, number, scheduled_date, pot) values (current_setting('t.c')::uuid, 99, '2030-01-01', 1)$$, 'permission denied', 'c: insert rounds denied');
select pg_temp.fails($$insert into public.payments (committee_id, round_id, share_id, amount, paid_on, method) values (current_setting('t.c')::uuid, current_setting('t.r1')::uuid, current_setting('t.s2')::uuid, 1, '2027-01-01', 'cash')$$, 'permission denied', 'c: insert payments denied');
select pg_temp.fails($$update public.payments set amount = 1$$, 'permission denied', 'c: update payments denied');
select pg_temp.fails($$delete from public.payments$$, 'permission denied', 'c: delete payments denied');
select pg_temp.fails($$update public.committee_members set role = 'manager'$$, 'permission denied', 'c: update committee_members denied');
select pg_temp.fails($$update public.profiles set full_name = 'x'$$, 'permission denied', 'c: update profiles denied');
select pg_temp.fails($$delete from public.notifications$$, 'permission denied', 'c: delete notifications denied');

-- ---------- a: manager ----------
select pg_temp.as_user(:a);
select pg_temp.ok((select count(*) from public.payments) = 2, 'a: sees all base payments');
select pg_temp.ok((select count(*) from public.activity_log) > 0, 'a: sees activity_log');
select pg_temp.ok((select count(*) from public.activity_log where committee_id = current_setting('t.c')::uuid and table_name = 'payments' and action = 'insert' and actor_id = :a and new_data ->> 'txn_id' = 'TXN-A') = 1, 'activity_log recorded payment insert with actor');
select pg_temp.ok((select count(*) from public.activity_log where table_name = 'committees' and row_id = current_setting('t.c')::uuid) >= 1, 'activity_log committees uses own id as committee_id');
select pg_temp.fails($$update public.payments set amount = 1$$, 'permission denied', 'a: update payments denied');
select pg_temp.fails($$insert into public.payments (committee_id, round_id, share_id, amount, paid_on, method) values (current_setting('t.c')::uuid, current_setting('t.r1')::uuid, current_setting('t.s2')::uuid, 1, '2027-01-01', 'cash')$$, 'permission denied', 'a: insert payments denied');
select pg_temp.fails($$delete from public.payments$$, 'permission denied', 'a: delete payments denied');
select pg_temp.fails($$update public.rounds set pot = 1$$, 'permission denied', 'a: update rounds denied');
select pg_temp.fails($$insert into public.activity_log (committee_id, table_name, row_id, action) values (current_setting('t.c')::uuid, 'x', gen_random_uuid(), 'insert')$$, 'permission denied', 'a: insert activity_log denied');

-- ---------- device_tokens own rows still writable ----------
select pg_temp.as_user(:c);
select pg_temp.ok((select count(*) from public.device_tokens) >= 0, 'c: device_tokens readable');
insert into public.device_tokens (user_id, token, platform) values (:c, 'tok-1', 'android');
select pg_temp.ok((select count(*) from public.device_tokens) = 1, 'c: can insert own device token');

-- ---------- anon ----------
select pg_temp.as_admin_db();
select pg_temp.ok((select count(*) from information_schema.role_table_grants where table_schema = 'public' and grantee in ('anon', 'public')) = 0, 'anon/public have no table grants in public');
select pg_temp.ok((select count(*) from pg_views v where schemaname = 'public' and viewname in ('payments_public', 'member_profiles') and has_table_privilege('anon', format('public.%I', viewname), 'select')) = 0, 'anon cannot select views');

-- ---------- realtime ----------
select pg_temp.ok((select count(*) from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename in ('rounds', 'payments', 'notifications')) = 3, 'realtime publishes rounds, payments, notifications');
rollback;
