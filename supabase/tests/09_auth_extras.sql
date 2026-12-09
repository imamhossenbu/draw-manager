\ir _helpers.sql
\set a '''00000000-0000-0000-0000-00000000000a'''
\set b '''00000000-0000-0000-0000-00000000000b'''
select pg_temp.new_user(:a, 'করিম', '01712345678');
select pg_temp.new_user(:b, 'রহিম', '01812990011');
-- a has a committee_members copy of its phone
select pg_temp.as_user(:a);
select public.create_committee('মাসিক', 1000, 'monthly_day', 10, '2027-01-10', 'exclude');

-- same number, other format: no-op success
select public.change_my_phone('+8801712345678');
select public.change_my_phone('০১৭১২৩৪৫৬৭৮');
select pg_temp.as_admin_db();
select pg_temp.ok((select phone from public.profiles where id = :a) = '+8801712345678', 'same number in other format is a no-op');

-- other account's number
select pg_temp.as_user(:a);
select pg_temp.fails($$select public.change_my_phone('01812990011')$$, 'PHONE_TAKEN', 'a cannot take b''s number');
select pg_temp.fails($$select public.change_my_phone('12345')$$, 'INVALID_PHONE', 'bad number rejected');

-- real change updates profile and committee_members copy
select public.change_my_phone('01912345678');
select pg_temp.as_admin_db();
select pg_temp.ok((select phone from public.profiles where id = :a) = '+8801912345678', 'profile phone changed');
select pg_temp.ok((select count(*) from public.committee_members where user_id = :a and phone is distinct from '+8801912345678') = 0
  and (select count(*) from public.committee_members where user_id = :a) > 0, 'committee_members phone copy follows');
select pg_temp.ok((select count(*) from public.committee_members where user_id = :b) = 0, 'b untouched');

-- anon cannot call
reset role;
set local role anon;
select pg_temp.fails($$select public.change_my_phone('01912345670')$$, 'permission denied', 'anon cannot execute change_my_phone');
select pg_temp.as_admin_db();

-- mark_password_changed
update public.profiles set must_change_password = true where id = :a;
select pg_temp.as_user(:b);
select public.mark_password_changed();
select pg_temp.as_admin_db();
select pg_temp.ok((select must_change_password from public.profiles where id = :a), 'b does not clear a''s flag');
select pg_temp.as_user(:a);
select public.mark_password_changed();
select pg_temp.as_admin_db();
select pg_temp.ok(not (select must_change_password from public.profiles where id = :a), 'a cleared own flag');

-- email_codes: closed to authenticated
select pg_temp.ok(exists (select 1 from pg_tables where schemaname = 'public' and tablename = 'email_codes' and rowsecurity), 'email_codes has RLS');
select pg_temp.as_user(:a);
select pg_temp.fails($$select * from public.email_codes$$, 'permission denied', 'authenticated cannot select email_codes');
select pg_temp.fails($$insert into public.email_codes (user_id, purpose, code_hash, expires_at) values ('00000000-0000-0000-0000-00000000000a', 'reset', 'x', now())$$, 'permission denied', 'authenticated cannot insert email_codes');
select pg_temp.as_admin_db();
select pg_temp.ok(not has_table_privilege('anon', 'public.email_codes', 'select'), 'anon cannot select email_codes');
select pg_temp.ok(has_table_privilege('service_role', 'public.email_codes', 'select,insert,update,delete'), 'service_role has full access');

-- session revocation is service_role only
select pg_temp.ok(not has_function_privilege('authenticated', 'public._revoke_user_sessions(uuid)', 'execute'), 'authenticated cannot revoke sessions');
select pg_temp.ok(has_function_privilege('service_role', 'public._revoke_user_sessions(uuid)', 'execute'), 'service_role can revoke sessions');
rollback;
