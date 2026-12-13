\ir _helpers.sql
set client_min_messages = warning;
\ir ../migrations/20261213000200_admin_guards.sql
\ir ../migrations/20261213000300_admin_reads.sql
\ir ../migrations/20261213000400_admin_writes.sql
reset client_min_messages;
\set a '''00000000-0000-0000-0000-00000000000a'''
\set s '''00000000-0000-0000-0000-0000000000a5'''
\set b '''00000000-0000-0000-0000-00000000000b'''
\set c '''00000000-0000-0000-0000-00000000000c'''
select pg_temp.new_user(:a, 'সুপার', '01712345678');
select pg_temp.new_user(:s, 'সাপোর্ট', '01612345678');
select pg_temp.new_user(:b, 'রহিম', '01812990011');
select pg_temp.new_user(:c, 'করিম', '01512345678');

select pg_temp.as_admin_db();
insert into public.admin_roles (name, permissions) values ('Blocker', array['users.block','audit.view']);
insert into public.admins (user_id, role_id) select :a, id from public.admin_roles where name = 'Super Admin';
insert into public.admins (user_id, role_id) select :s, id from public.admin_roles where name = 'Blocker';
insert into auth.sessions (id, user_id, created_at, updated_at) values (gen_random_uuid(), :b, now(), now());
update public.app_config set latest_version = '1.0.0', min_version = '1.0.0', maintenance = false,
  soft_update = true, support_email = null where id = 1;

-- ---------- block ----------
select pg_temp.as_user(:s);
select public.admin_set_user_blocked(:b, true);
select pg_temp.as_admin_db();
select pg_temp.ok((select is_blocked from public.profiles where id = :b), 'b is blocked');
select pg_temp.ok((select admin_id from public.admin_audit_log where action = 'user.block' and target_id = :b::text) = :s::uuid, 'audit user.block by s');
select pg_temp.as_user(:s);
select pg_temp.fails($$select public.admin_set_user_blocked('00000000-0000-0000-0000-00000000000a', true)$$, 'ADMIN_TARGET', 's blocks admin a');
select pg_temp.fails($$select public.admin_set_user_blocked('00000000-0000-0000-0000-0000000000a5', true)$$, 'SELF_TARGET', 's blocks self');
select pg_temp.fails($$select public.admin_logout_everywhere('00000000-0000-0000-0000-00000000000b')$$, 'NO_PERMISSION', 's lacks reset_password');
select pg_temp.as_user(:c);
select pg_temp.fails($$select public.admin_set_user_blocked('00000000-0000-0000-0000-00000000000b', false)$$, 'NOT_ADMIN', 'c not admin');
select pg_temp.fails($$select public.admin_app_config()$$, 'NOT_ADMIN', 'c app config');
select pg_temp.fails($$select public.admin_list_audit()$$, 'NOT_ADMIN', 'c audit');

-- ---------- logout / password reset ----------
select pg_temp.as_admin_db();
insert into auth.sessions (id, user_id, created_at, updated_at) values (gen_random_uuid(), :b, now(), now());
select pg_temp.as_user(:a);
select public.admin_check_password_reset(:b);
select pg_temp.fails($$select public.admin_check_password_reset('00000000-0000-0000-0000-00000000000a')$$, 'SELF_TARGET', 'check self');
select pg_temp.fails($$select public.admin_check_password_reset(gen_random_uuid())$$, 'NOT_FOUND', 'check unknown');
select pg_temp.as_admin_db();
select pg_temp.ok(not (select must_change_password from public.profiles where id = :b), 'check changes nothing');
select pg_temp.as_user(:a);
select public.admin_finish_password_reset(:b);
select pg_temp.as_admin_db();
select pg_temp.ok((select must_change_password from public.profiles where id = :b), 'must_change_password set');
select pg_temp.ok(not exists (select 1 from auth.sessions where user_id = :b), 'b sessions revoked');
select pg_temp.ok((select detail from public.admin_audit_log where action = 'user.password_reset' and target_id = :b::text) = '{}', 'reset audit detail empty');
insert into auth.sessions (id, user_id, created_at, updated_at) values (gen_random_uuid(), :b, now(), now());
select pg_temp.as_user(:a);
select public.admin_logout_everywhere(:b);
select pg_temp.as_admin_db();
select pg_temp.ok(not exists (select 1 from auth.sessions where user_id = :b), 'logout everywhere');
select pg_temp.ok(exists (select 1 from public.admin_audit_log where action = 'user.logout_all' and target_id = :b::text), 'audit logout_all');

-- ---------- app config ----------
select pg_temp.as_user(:a);
select pg_temp.fails($$select public.admin_update_app_config('1.2','1.0.0',true,false,null,null,null,null,null,null)$$, 'BAD_VERSION', 'bad latest');
select pg_temp.fails($$select public.admin_update_app_config('1.2.0','x',true,false,null,null,null,null,null,null)$$, 'BAD_VERSION', 'bad min');
select pg_temp.fails($$select public.admin_update_app_config('1.0.0','1.1.0',true,false,null,null,null,null,null,null)$$, 'MIN_ABOVE_LATEST', 'min above latest');
select public.admin_update_app_config('1.10.0','1.9.0',true,false,null,null,null,'a@b.co',null,null);
select pg_temp.ok(public.admin_app_config()->>'latest_version' = '1.10.0' and public.admin_app_config()->>'updated_by_name' = 'সুপার', 'config updated, by name');
select pg_temp.as_admin_db();
select pg_temp.ok((select detail->'latest_version'->>'from' from public.admin_audit_log where action = 'app_config.update' order by id desc limit 1) = '1.0.0', 'audit from 1.0.0');
select pg_temp.ok((select (detail ? 'soft_update') or (detail ? 'maintenance') from public.admin_audit_log where action = 'app_config.update' order by id desc limit 1) = false, 'unchanged columns omitted');
select pg_temp.ok((select detail->'support_email'->>'to' from public.admin_audit_log where action = 'app_config.update' order by id desc limit 1) = 'a@b.co', 'audit support_email to');
select pg_temp.as_user(:a);
select public.admin_update_app_config('1.10.0','1.9.0',true,false,null,null,null,'a@b.co',null,null);
select pg_temp.as_admin_db();
select pg_temp.ok((select detail from public.admin_audit_log where action = 'app_config.update' order by id desc limit 1) = '{}', 'no change -> {} audit');

-- ---------- audit list ----------
select pg_temp.as_user(:a);
select pg_temp.ok(public.admin_list_audit(null, 'user.block', null, null, 25, 0)->>'total' = '1', 'audit total user.block');
select pg_temp.ok(public.admin_list_audit(null, 'user.block', null, null, 25, 0)#>>'{rows,0,target_label}' = 'রহিম', 'audit target_label');
select pg_temp.ok(public.admin_list_audit(null, 'user.block', null, null, 25, 0)#>>'{rows,0,admin_name}' = 'সাপোর্ট', 'audit admin_name');
select pg_temp.ok(public.admin_list_audit(:s, null, null, null, 25, 0)->>'total' = '1', 'audit filter by admin');
select pg_temp.ok(public.admin_list_audit(null, 'user.block', (now() at time zone 'Asia/Dhaka')::date, (now() at time zone 'Asia/Dhaka')::date, 25, 0)->>'total' = '1', 'audit date range inclusive');
select pg_temp.ok(public.admin_list_audit(null, 'user.block', (now() at time zone 'Asia/Dhaka')::date + 1, null, 25, 0)->>'total' = '0', 'audit from tomorrow empty');
select pg_temp.ok(jsonb_array_length(public.admin_list_audit(null, null, null, null, 1000, 0)->'rows') <= 100, 'limit clamped');
select pg_temp.ok(public.admin_audit_admins() @> jsonb_build_array(jsonb_build_object('id', :s::uuid, 'name', 'সাপোর্ট')), 'audit admins lists s');
select pg_temp.as_user(:s);
select pg_temp.fails($$select public.admin_app_config()$$, 'NO_PERMISSION', 's no app_control');
select pg_temp.ok(public.admin_list_audit()->>'total' is not null, 's (audit.view) lists audit');
rollback;
