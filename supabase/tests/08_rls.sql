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

-- ---------- phones hidden ----------
select pg_temp.fails($$select phone from public.committee_members$$, 'permission denied', 'c: phone column denied');
select pg_temp.ok((select count(*) from public.committee_members where display_name is not null) = 3, 'c: can still read display_name of members');
select pg_temp.fails($$select * from public.committee_member_contacts(current_setting('t.c')::uuid)$$, 'NOT_MANAGER', 'c: contacts RPC NOT_MANAGER');
select pg_temp.as_user(:a);
select pg_temp.ok((select phone from public.committee_member_contacts(current_setting('t.c')::uuid) where member_id = current_setting('t.ma')::uuid) = '+8801712345678', 'a: contacts RPC returns phones');
select pg_temp.as_user(:c);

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
select pg_temp.ok((select count(*) from public.device_tokens) = 0, 'c: sees 0 device_tokens before insert');
select pg_temp.fails($$insert into public.device_tokens (user_id, token, platform) values ('00000000-0000-0000-0000-00000000000a', 'tok-a', 'android')$$, 'row-level security', 'c: cannot insert token for a');
insert into public.device_tokens (user_id, token, platform) values (:c, 'tok-1', 'android');
select pg_temp.ok((select count(*) from public.device_tokens) = 1, 'c: can insert own device token');
select pg_temp.fails($$update public.device_tokens set user_id = '00000000-0000-0000-0000-00000000000a'$$, 'row-level security', 'c: cannot reassign token to a');
select pg_temp.as_user(:a);
select pg_temp.ok((select count(*) from public.device_tokens) = 0, 'a: cannot see c''s device token');

-- ---------- second committee Y (d manager), rejected user e ----------
select pg_temp.as_admin_db();
select pg_temp.new_user('00000000-0000-0000-0000-00000000000e', 'এ', '01512345671');
select pg_temp.as_user(:d);
select set_config('t.y', public.create_committee('Y', 1000, 'monthly_day', 10, '2027-01-10', 'exclude')::text, false);
select set_config('t.md', (select id::text from public.committee_members where committee_id = current_setting('t.y')::uuid and user_id = :d), false);
select public.add_shares(current_setting('t.md')::uuid, 2);
select set_config('t.ycode', (select join_code from public.committees where id = current_setting('t.y')::uuid), false);
select pg_temp.as_user('00000000-0000-0000-0000-00000000000e');
select set_config('t.ereq', public.request_join(current_setting('t.ycode'))::text, false);
select pg_temp.as_user(:d);
select public.respond_join_request(current_setting('t.ereq')::uuid, false, 0, null);
select pg_temp.as_user('00000000-0000-0000-0000-00000000000e');
select pg_temp.ok((select count(*) from public.payments_public) = 0, 'rejected e: 0 payments_public');
select pg_temp.ok((select count(*) from public.member_profiles where id <> '00000000-0000-0000-0000-00000000000e') = 0, 'rejected e: no other profiles');
select pg_temp.ok((select count(*) from public.shares) = 0 and (select count(*) from public.rounds) = 0, 'rejected e: no shares/rounds');

-- d (member of Y only) sees nothing of X
select pg_temp.as_user(:d);
select pg_temp.ok((select count(*) from public.committees where id = current_setting('t.c')::uuid) = 0, 'd: no committee X');
select pg_temp.ok((select count(*) from public.committee_members where committee_id = current_setting('t.c')::uuid) = 0, 'd: no members of X');
select pg_temp.ok((select count(*) from public.shares where committee_id = current_setting('t.c')::uuid) = 0, 'd: no shares of X');
select pg_temp.ok((select count(*) from public.rounds where committee_id = current_setting('t.c')::uuid) = 0, 'd: no rounds of X');
select pg_temp.ok((select count(*) from public.payments where committee_id = current_setting('t.c')::uuid) = 0, 'd: no payments of X');
select pg_temp.ok((select count(*) from public.payments_public where committee_id = current_setting('t.c')::uuid) = 0, 'd: no payments_public of X');
select pg_temp.ok((select count(*) from public.payment_log where committee_id = current_setting('t.c')::uuid) = 0, 'd: no payment_log of X');
select pg_temp.ok((select count(*) from public.activity_log where committee_id = current_setting('t.c')::uuid) = 0, 'd: no activity_log of X');
select pg_temp.ok((select count(*) from public.member_profiles where id in (:a, :c)) = 0, 'd: a and c profiles hidden');
select pg_temp.fails($$select * from public.committee_member_contacts(current_setting('t.c')::uuid)$$, 'NOT_MANAGER', 'd: cannot fetch X contacts');
-- c sees nothing of Y
select pg_temp.as_user(:c);
select pg_temp.ok((select count(*) from public.committees where id = current_setting('t.y')::uuid) = 0, 'c: no committee Y');
select pg_temp.ok((select count(*) from public.shares where committee_id = current_setting('t.y')::uuid) = 0, 'c: no shares of Y');
select pg_temp.ok((select count(*) from public.committee_members where committee_id = current_setting('t.y')::uuid) = 0, 'c: no members of Y');
select pg_temp.ok((select count(*) from public.member_profiles where id = :d) = 0, 'c: d profile hidden');

-- activity_log update / delete (Y is in setup; d manages it)
select pg_temp.as_user(:d);
select public.update_committee(current_setting('t.y')::uuid, 'Y2', 'warn');
select pg_temp.ok((select count(*) from public.activity_log where table_name = 'committees' and action = 'update' and actor_id = :d and old_data ->> 'name' = 'Y' and new_data ->> 'name' = 'Y2' and committee_id = current_setting('t.y')::uuid) = 1, 'activity_log update has old/new');
select set_config('t.ysh', (select id::text from public.shares where committee_id = current_setting('t.y')::uuid limit 1), false);
select public.remove_share(current_setting('t.ysh')::uuid);
select pg_temp.ok((select count(*) from public.activity_log where table_name = 'shares' and action = 'delete' and row_id = current_setting('t.ysh')::uuid and old_data is not null and new_data is null) = 1, 'activity_log delete has old_data');

-- ---------- anon ----------
select pg_temp.as_admin_db();
select pg_temp.ok((select count(*) from information_schema.role_table_grants where table_schema = 'public' and grantee in ('anon', 'public') and table_name <> 'app_config') = 0, 'anon/public have no table grants in public (except app_config)');
select pg_temp.ok(not has_table_privilege('anon', 'public.app_config', 'select')
  and not has_table_privilege('anon', 'public.app_config', 'insert,update,delete')
  and has_column_privilege('anon', 'public.app_config', 'min_version', 'select')
  and not has_column_privilege('anon', 'public.app_config', 'updated_by', 'select')
  and not has_column_privilege('anon', 'public.app_config', 'min_version', 'update')
  and (select array_agg(distinct privilege_type::text) from information_schema.column_privileges where table_schema = 'public' and table_name = 'app_config' and grantee = 'anon') = array['SELECT'], 'anon: only column-level SELECT on app_config, not updated_by');
select pg_temp.ok((select count(*) from pg_views v where schemaname = 'public' and viewname in ('payments_public', 'member_profiles') and has_table_privilege('anon', format('public.%I', viewname), 'select')) = 0, 'anon cannot select views');

-- ---------- realtime ----------
select pg_temp.ok((select count(*) from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename in ('rounds', 'payments', 'notifications', 'payment_log')) = 4, 'realtime publishes rounds, payments, notifications, payment_log');
rollback;
