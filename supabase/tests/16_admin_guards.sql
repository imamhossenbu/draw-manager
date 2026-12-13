\ir _helpers.sql
set client_min_messages = warning;
\ir ../migrations/20261213000200_admin_guards.sql
reset client_min_messages;
\set a '''00000000-0000-0000-0000-00000000000a'''
\set s '''00000000-0000-0000-0000-0000000000a5'''
\set b '''00000000-0000-0000-0000-00000000000b'''
\set c '''00000000-0000-0000-0000-00000000000c'''
select pg_temp.new_user(:a, 'সুপার', '01712345678');
select pg_temp.new_user(:s, 'সাপোর্ট', '01612345678');
select pg_temp.new_user(:b, 'রহিম', '01812990011');
select pg_temp.new_user(:c, 'সালমা', '01912345678');
create function pg_temp.as_caller(p uuid) returns void language plpgsql as $$
begin execute 'reset role'; perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true); end $$;

-- ---------- seeds ----------
select pg_temp.as_admin_db();
insert into public.admin_roles (name, permissions) values ('Support', array['users.view','users.reset_password','users.block']);
insert into public.admins (user_id, role_id) select :a, id from public.admin_roles where name = 'Super Admin';
insert into public.admins (user_id, role_id) select :s, id from public.admin_roles where name = 'Support';

-- ---------- permission key ----------
select pg_temp.ok(cardinality(public.admin_permission_keys()) = 10 and 'users.block' = any (public.admin_permission_keys()), '10 keys incl users.block');
select pg_temp.ok(cardinality((select permissions from public.admin_roles where name = 'Super Admin')) = 10
  and (select permissions from public.admin_roles where name = 'Super Admin') @> array['users.block'], 'Super Admin role has 10');

-- ---------- block enforced ----------
select pg_temp.as_user(:b);
select public.request_account_deletion();
select public.cancel_account_deletion();
select pg_temp.as_admin_db();
insert into auth.sessions (id, user_id, created_at, updated_at) values (gen_random_uuid(), :b, now(), now());
select pg_temp.ok((select count(*) from auth.sessions where user_id = :b) = 1, 'b has a session');
select public._set_user_blocked(:b, true);
select pg_temp.ok((select count(*) from auth.sessions where user_id = :b) = 0, 'block revoked b sessions');
select pg_temp.ok((select banned_until from auth.users where id = :b) > now() + interval '50 years', 'b banned_until set');
select pg_temp.as_user(:b);
select pg_temp.fails('select public.request_account_deletion()', 'USER_BLOCKED', 'blocked user RPC refused');
select pg_temp.as_admin_db();
select public._set_user_blocked(:b, false);
select pg_temp.ok((select banned_until from auth.users where id = :b) is null, 'unblock clears banned_until');
select pg_temp.as_user(:b);
select public.request_account_deletion();
select public.cancel_account_deletion();

-- blocked admin loses admin powers
select pg_temp.as_user(:s);
select pg_temp.ok(public.is_admin() and public.has_permission('users.view'), 's is admin before block');
select pg_temp.as_admin_db();
select public._set_user_blocked(:s, true);
select pg_temp.as_user(:s);
select pg_temp.ok(not public.is_admin() and not public.has_permission('users.view'), 'blocked admin is not admin');
select pg_temp.as_admin_db();
select public._set_user_blocked(:s, false);

-- ---------- target guards ----------
select pg_temp.as_caller(:s);
select pg_temp.fails('select public._guard_user_target(' || quote_literal(:s) || ')', 'SELF_TARGET', 'support cannot target self');
select pg_temp.fails('select public._guard_user_target(' || quote_literal(:a) || ')', 'ADMIN_TARGET', 'support cannot target super admin');
select pg_temp.fails('select public._guard_user_target(gen_random_uuid())', 'NOT_FOUND', 'unknown target');
select public._guard_user_target(:b);
select pg_temp.as_caller(:a);
select public._guard_user_target(:s);
select pg_temp.ok(public._is_super(), 'a is super');
select pg_temp.as_caller(:s);
select pg_temp.ok(not public._is_super(), 's is not super');

-- ---------- blocked user cannot become manager ----------
select pg_temp.as_admin_db();
insert into public.committees (name, installment, cadence, cadence_value, first_draw_date, join_code, status, manager_id)
  values ('BM', 100, 'monthly_day', 1, '2027-01-01', 'BMJOIN1', 'setup', :b);
insert into public.committee_members (committee_id, user_id, display_name, role, status)
  select id, :c, 'সালমা', 'member', 'approved' from public.committees where name = 'BM';
select set_config('t.bm', (select id::text from public.committees where name = 'BM'), true);
select public._set_user_blocked(:c, true);
select pg_temp.as_user(:a);
select pg_temp.fails($$select public.admin_change_manager(current_setting('t.bm')::uuid, '00000000-0000-0000-0000-00000000000c')$$,
  'TARGET_BLOCKED', 'blocked member cannot become manager');
rollback;
