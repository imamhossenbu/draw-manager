\ir _helpers.sql
\set a '''00000000-0000-0000-0000-00000000000a'''
\set b '''00000000-0000-0000-0000-00000000000b'''
\set c '''00000000-0000-0000-0000-00000000000c'''
\set d '''00000000-0000-0000-0000-00000000000d'''
\set e '''00000000-0000-0000-0000-00000000000e'''
\set f '''00000000-0000-0000-0000-00000000000f'''
select pg_temp.new_user(:a, 'করিম', '01712345678');
select pg_temp.new_user(:b, 'রহিম', '01812990011');
select pg_temp.new_user(:c, 'সালমা', '01912345678');
select pg_temp.new_user(:d, 'ডি', '01612345678');
select pg_temp.new_user(:e, 'ই', '01512345678');
select pg_temp.new_user(:f, 'এফ', '01412345678');
create function pg_temp.as_service() returns void language plpgsql as $$
begin execute 'reset role'; execute 'set local role service_role'; end $$;
grant execute on function pg_temp.as_service() to authenticated;

select pg_temp.as_user(:a);
select public.create_committee('মাসিক', 1000, 'monthly_day', 10, '2027-01-10', 'exclude');
select pg_temp.as_user(:b);
select public.create_committee('অন্য', 1000, 'monthly_day', 10, '2027-01-10', 'exclude');

-- ---------- _change_phone (service_role only) ----------
select pg_temp.as_user(:a);
select pg_temp.fails($$select public._change_phone('00000000-0000-0000-0000-00000000000a', '01911111111')$$, 'permission denied', 'authenticated cannot call _change_phone');
select pg_temp.fails($$select public.change_my_phone('01911111111')$$, 'does not exist', 'change_my_phone is gone');
select pg_temp.as_service();
select pg_temp.ok(public._change_phone(:a, '০১৭১২৩৪৫৬৭৮') = '+8801712345678', 'same number in other format: no-op, returns old');
select pg_temp.ok((select phone from public.profiles where id = :a) = '+8801712345678', 'phone unchanged');
select pg_temp.fails($$select public._change_phone('00000000-0000-0000-0000-00000000000a', '01812990011')$$, 'PHONE_TAKEN', 'cannot take b''s number');
select pg_temp.fails($$select public._change_phone('00000000-0000-0000-0000-00000000000a', '12345')$$, 'INVALID_PHONE', 'bad number rejected');
select pg_temp.ok(public._change_phone(:a, '01711111111') = '+8801712345678', 'real change returns old number');
select pg_temp.as_admin_db();
select pg_temp.ok((select phone from public.profiles where id = :a) = '+8801711111111', 'profile phone changed');
select pg_temp.ok((select count(*) from public.committee_members where user_id = :a) > 0
  and (select count(*) from public.committee_members where user_id = :a and phone is distinct from '+8801711111111') = 0, 'a committee_members copy follows');
select pg_temp.ok((select count(*) from public.committee_members where user_id = :b and phone is distinct from '+8801812990011') = 0
  and (select count(*) from public.committee_members where user_id = :b) > 0, 'b committee_members phone untouched');
select pg_temp.as_service();
select public._change_phone(:a, '01712345678');   -- revert path used by the Edge Function
select pg_temp.ok((select phone from public.profiles where id = :a) = '+8801712345678', 'revert works');
reset role;
set local role anon;
select pg_temp.fails($$select public._change_phone('00000000-0000-0000-0000-00000000000a', '01911111111')$$, 'permission denied', 'anon cannot call _change_phone');
select pg_temp.as_admin_db();

-- ---------- mark_password_changed ----------
update public.profiles set must_change_password = true where id = :a;
select pg_temp.as_user(:b);
select public.mark_password_changed();
select pg_temp.as_admin_db();
select pg_temp.ok((select must_change_password from public.profiles where id = :a), 'b does not clear a''s flag');
select pg_temp.as_user(:a);
select public.mark_password_changed();
select pg_temp.as_admin_db();
select pg_temp.ok(not (select must_change_password from public.profiles where id = :a), 'a cleared own flag');

-- ---------- email_codes closed to authenticated / anon ----------
select pg_temp.ok(exists (select 1 from pg_tables where schemaname = 'public' and tablename = 'email_codes' and rowsecurity), 'email_codes has RLS');
select pg_temp.as_user(:a);
select pg_temp.fails($$select * from public.email_codes$$, 'permission denied', 'authenticated cannot select email_codes');
select pg_temp.fails($$insert into public.email_codes (user_id, purpose, code_hash, expires_at) values ('00000000-0000-0000-0000-00000000000a', 'reset', 'x', now())$$, 'permission denied', 'authenticated cannot insert email_codes');
select pg_temp.fails($$select public._email_code_issue('00000000-0000-0000-0000-00000000000a', 'reset', 'a@b.c', 'h')$$, 'permission denied', 'authenticated cannot call _email_code_issue');
select pg_temp.fails($$select public._email_code_check('00000000-0000-0000-0000-00000000000a', 'reset', 'h')$$, 'permission denied', 'authenticated cannot call _email_code_check');
select pg_temp.as_admin_db();
select pg_temp.ok(not has_table_privilege('anon', 'public.email_codes', 'select'), 'anon cannot select email_codes');
select pg_temp.ok(has_table_privilege('service_role', 'public.email_codes', 'select,insert,update,delete'), 'service_role has full access');

-- ---------- _email_code_issue: 60 s gap, 5 per hour ----------
select pg_temp.as_service();
select set_config('t.id1', public._email_code_issue(:c, 'reset', 'c@x.com', 'h1')::text, false);
select pg_temp.ok(current_setting('t.id1') <> '', 'first send allowed');
select pg_temp.ok(public._email_code_issue(:c, 'reset', 'c@x.com', 'h2') is null, 'second send within 60 s refused');
select pg_temp.as_admin_db();
update public.email_codes set created_at = now() - interval '2 minutes' where user_id = :c;
select pg_temp.as_service();
select pg_temp.ok(public._email_code_issue(:c, 'reset', 'c@x.com', 'h2') is not null, 'send after the gap allowed');
select pg_temp.ok((select consumed_at is not null from public.email_codes where id = current_setting('t.id1')::uuid), 'old open code voided by the new one');
select pg_temp.as_admin_db();
update public.email_codes set created_at = now() - interval '5 minutes' where user_id = :c and consumed_at is null;
select pg_temp.as_service();
select pg_temp.ok(public._email_code_issue(:c, 'reset', 'c@x.com', 'h3') is not null, '3rd send');
select pg_temp.as_admin_db();
update public.email_codes set created_at = now() - interval '4 minutes' where user_id = :c and consumed_at is null;
select pg_temp.as_service();
select pg_temp.ok(public._email_code_issue(:c, 'reset', 'c@x.com', 'h4') is not null, '4th send');
select pg_temp.as_admin_db();
update public.email_codes set created_at = now() - interval '3 minutes' where user_id = :c and consumed_at is null;
select pg_temp.as_service();
select pg_temp.ok(public._email_code_issue(:c, 'reset', 'c@x.com', 'h5') is not null, '5th send');
select pg_temp.as_admin_db();
update public.email_codes set created_at = now() - interval '2 minutes' where user_id = :c and consumed_at is null;
select pg_temp.as_service();
select pg_temp.ok(public._email_code_issue(:c, 'reset', 'c@x.com', 'h6') is null, '6th send in the hour refused');

-- ---------- _email_code_check ----------
select pg_temp.ok(public._email_code_issue(:d, 'reset', 'd@x.com', 'good') is not null, 'd: code issued');
select pg_temp.ok(not public._email_code_check(:d, 'reset', 'bad1'), 'd: wrong 1');
select pg_temp.ok(not public._email_code_check(:d, 'reset', 'bad2'), 'd: wrong 2');
select pg_temp.ok(not public._email_code_check(:d, 'reset', 'bad3'), 'd: wrong 3');
select pg_temp.ok(not public._email_code_check(:d, 'reset', 'bad4'), 'd: wrong 4');
select pg_temp.ok(not public._email_code_check(:d, 'reset', 'bad5'), 'd: wrong 5');
select pg_temp.ok(not public._email_code_check(:d, 'reset', 'good'), 'd: correct 6th try fails (code voided)');
select pg_temp.as_admin_db();
select pg_temp.ok((select attempts from public.email_codes where user_id = :d) = 5, 'd: exactly 5 attempts counted');
select pg_temp.as_service();
select pg_temp.ok(public._email_code_issue(:e, 'verify', 'e@x.com', 'good') is not null, 'e: code issued');
select pg_temp.ok(not public._email_code_check(:e, 'reset', 'good'), 'e: other purpose does not match');
select pg_temp.ok(public._email_code_check(:e, 'verify', 'good'), 'e: correct code passes');
select pg_temp.ok(not public._email_code_check(:e, 'verify', 'good'), 'e: correct code is single use');
select pg_temp.as_admin_db();
select pg_temp.ok((select consumed_at is not null from public.email_codes where user_id = :e), 'e: consumed');
-- expiry
select pg_temp.as_service();
select public._email_code_issue(:b, 'reset', 'b@x.com', 'good');
select pg_temp.as_admin_db();
update public.email_codes set expires_at = now() - interval '1 second' where user_id = :b;
select pg_temp.as_service();
select pg_temp.ok(not public._email_code_check(:b, 'reset', 'good'), 'b: expired code fails');

-- ---------- 10 wrong per 24 h across codes ----------
select public._email_code_issue(:f, 'reset', 'f@x.com', 'good');
select pg_temp.as_admin_db();
update public.email_codes set attempts = 4, created_at = now() - interval '2 hours' where user_id = :f;
update public.email_codes set consumed_at = now() where user_id = :f;
select pg_temp.as_service();
select pg_temp.ok(public._email_code_issue(:f, 'reset', 'f@x.com', 'good2') is not null, 'f: 2nd code');
select pg_temp.as_admin_db();
update public.email_codes set attempts = 4, created_at = now() - interval '90 minutes' where user_id = :f and consumed_at is null;
select pg_temp.as_service();
select pg_temp.ok(public._email_code_issue(:f, 'reset', 'f@x.com', 'good3') is not null, 'f: 3rd code (8 wrong so far)');
select pg_temp.ok(not public._email_code_check(:f, 'reset', 'x1'), 'f: wrong 9');
select pg_temp.ok(not public._email_code_check(:f, 'reset', 'x2'), 'f: wrong 10');
select pg_temp.ok(not public._email_code_check(:f, 'reset', 'good3'), 'f: correct code refused after 10 wrong in 24 h');
select pg_temp.as_admin_db();
update public.email_codes set created_at = now() - interval '2 hours' where user_id = :f;
select pg_temp.as_service();
select pg_temp.ok(public._email_code_issue(:f, 'reset', 'f@x.com', 'good4') is null, 'f: sends refused after the cap');

-- ---------- activity_log accepts the reset audit row (service_role) ----------
select pg_temp.as_service();
insert into public.activity_log (committee_id, actor_id, table_name, row_id, action)
values (gen_random_uuid(), :a, 'auth', :b, 'reset_password');
select pg_temp.ok((select count(*) from public.activity_log where action = 'reset_password') = 1, 'activity_log accepts reset_password row');
select pg_temp.as_admin_db();

-- ---------- _revoke_user_sessions ----------
select pg_temp.ok(not has_function_privilege('authenticated', 'public._revoke_user_sessions(uuid)', 'execute'), 'authenticated cannot revoke sessions');
select pg_temp.ok(not has_function_privilege('anon', 'public._revoke_user_sessions(uuid)', 'execute'), 'anon cannot revoke sessions');
select pg_temp.ok(has_function_privilege('service_role', 'public._revoke_user_sessions(uuid)', 'execute'), 'service_role can revoke sessions');
insert into auth.sessions (id, user_id, created_at) values ('11111111-1111-1111-1111-111111111111', :a, now());
insert into auth.refresh_tokens (instance_id, token, user_id, session_id, revoked)
  values ('00000000-0000-0000-0000-000000000000', 'tok-test', :a::text, '11111111-1111-1111-1111-111111111111', false);
select pg_temp.as_service();
select public._revoke_user_sessions(:a);
select pg_temp.as_admin_db();
select pg_temp.ok((select count(*) from auth.sessions where user_id = :a) = 0, 'session row deleted');
select pg_temp.ok((select count(*) from auth.refresh_tokens where session_id = '11111111-1111-1111-1111-111111111111') = 0, 'refresh token cascaded');
rollback;
