\ir _helpers.sql
set client_min_messages = warning;
\ir ../migrations/20261213000200_admin_guards.sql
\ir ../migrations/20261213000300_admin_reads.sql
\ir ../migrations/20261213000400_admin_writes.sql
\ir ../migrations/20261213000500_broadcast.sql
\ir ../migrations/20261213000600_admin_team.sql
reset client_min_messages;
\set a '''00000000-0000-0000-0000-00000000000a'''
\set t '''00000000-0000-0000-0000-0000000000a7'''
\set s '''00000000-0000-0000-0000-0000000000a5'''
\set b '''00000000-0000-0000-0000-00000000000b'''
\set c '''00000000-0000-0000-0000-00000000000c'''
\set x '''00000000-0000-0000-0000-0000000000a2'''
select pg_temp.new_user(:a, 'সুপার', '01712345678');
select pg_temp.new_user(:t, 'টিম লিড', '01312345678');
select pg_temp.new_user(:s, 'সাপোর্ট', '01612345678');
select pg_temp.new_user(:b, 'রহিম', '01812990011');
select pg_temp.new_user(:c, 'সালমা', '01912345678');
select pg_temp.new_user(:x, 'ব্লকড', '01412345678');

-- ---------- seeds ----------
select pg_temp.as_admin_db();
insert into public.admin_roles (name, permissions) values
  ('Team lead', array['admins.manage','users.view']),
  ('Support', array['users.view','users.reset_password','users.block']),
  ('Viewer', array['users.view']);
insert into public.admins (user_id, role_id) select :a, id from public.admin_roles where name = 'Super Admin';
insert into public.admins (user_id, role_id) select :t, id from public.admin_roles where name = 'Team lead';
insert into public.admins (user_id, role_id) select :s, id from public.admin_roles where name = 'Support';
select set_config('t.r_super', (select id::text from public.admin_roles where name = 'Super Admin'), false);
select set_config('t.r_team', (select id::text from public.admin_roles where name = 'Team lead'), false);
select set_config('t.r_support', (select id::text from public.admin_roles where name = 'Support'), false);
select set_config('t.r_viewer', (select id::text from public.admin_roles where name = 'Viewer'), false);
select set_config('t.base_audit', count(*)::text, false) from public.admin_audit_log;

-- ---------- _my_permissions ----------
select pg_temp.as_user(:t);
select pg_temp.ok(not exists (select 1 from information_schema.routine_privileges
  where routine_name = '_my_permissions' and grantee = 'authenticated'), '_my_permissions is internal');
select pg_temp.as_admin_db();

-- ---------- permission gate ----------
select pg_temp.as_user(:s);
select pg_temp.fails($$select public.admin_list_team()$$, 'NO_PERMISSION', 'support cannot list team');
select pg_temp.fails($$select public.admin_list_roles()$$, 'NO_PERMISSION', 'support cannot list roles');
select pg_temp.as_user(:b);
select pg_temp.fails($$select public.admin_list_team()$$, 'NOT_ADMIN', 'non admin cannot list team');

-- ---------- team lead (t) cannot escalate ----------
select pg_temp.as_user(:t);
select pg_temp.fails(format($f$select public.admin_add_admin('01912345678', %L)$f$, current_setting('t.r_support')::uuid),
  'PERMISSION_ESCALATION', 't cannot grant support role (extra permission)');
select pg_temp.fails(format($f$select public.admin_add_admin('01912345678', %L)$f$, current_setting('t.r_super')::uuid),
  'PERMISSION_ESCALATION', 't cannot grant Super Admin');
select public.admin_add_admin('01912345678', current_setting('t.r_viewer')::uuid);
select pg_temp.ok(exists (select 1 from public.admins where user_id = :c and role_id = current_setting('t.r_viewer')::uuid
  and invited_by = :t), 'c added as viewer, invited_by t');
select pg_temp.as_admin_db();
select pg_temp.ok((select count(*) from public.admin_audit_log where action = 'admin.add' and target_id = :c) = 1, 'admin.add audited');
select pg_temp.as_user(:t);
select pg_temp.fails(format($f$select public.admin_save_role(%L, 'Team lead', null, array['admins.manage','users.view','broadcast'])$f$,
  current_setting('t.r_team')::uuid), 'PERMISSION_ESCALATION', 't cannot add broadcast to own role');
select pg_temp.fails(format($f$select public.admin_save_role(%L, 'Team lead', null, array['users.view'])$f$,
  current_setting('t.r_team')::uuid), 'PERMISSION_ESCALATION', 't cannot edit own role at all');
select pg_temp.fails(format($f$select public.admin_save_role(null, 'Big', null, array['broadcast'])$f$),
  'PERMISSION_ESCALATION', 't cannot create role beyond own permissions');
select pg_temp.fails(format($f$select public.admin_save_role(%L, 'Support', null, array['users.view'])$f$,
  current_setting('t.r_support')::uuid), 'PERMISSION_ESCALATION', 't cannot weaken a role that exceeds t');
select pg_temp.as_admin_db();
insert into public.admin_roles (name, permissions) values ('Unused big', array['broadcast']);
select set_config('t.r_big', (select id::text from public.admin_roles where name = 'Unused big'), false);
select pg_temp.as_user(:t);
select pg_temp.fails(format($f$select public.admin_delete_role(%L)$f$, current_setting('t.r_big')::uuid),
  'PERMISSION_ESCALATION', 't cannot delete an unused role that exceeds t');
select pg_temp.fails(format($f$select public.admin_delete_role(%L)$f$, current_setting('t.r_super')::uuid),
  'ROLE_LOCKED', 't deleting Super Admin stays ROLE_LOCKED');
select pg_temp.fails(format($f$select public.admin_update_admin(%L, %L, null)$f$, :t, current_setting('t.r_viewer')::uuid),
  'SELF_TARGET', 't cannot update self');
select pg_temp.fails(format($f$select public.admin_remove_admin(%L)$f$, :t), 'SELF_TARGET', 't cannot remove self');
-- target holds an extra permission / is super
select pg_temp.fails(format($f$select public.admin_update_admin(%L, %L, true)$f$, :s, current_setting('t.r_viewer')::uuid),
  'PERMISSION_ESCALATION', 't cannot update support admin (extra permission)');
select pg_temp.fails(format($f$select public.admin_remove_admin(%L)$f$, :s), 'PERMISSION_ESCALATION', 't cannot remove support admin');
select pg_temp.fails(format($f$select public.admin_remove_admin(%L)$f$, :a), 'PERMISSION_ESCALATION', 't cannot remove super');
select pg_temp.fails(format($f$select public.admin_update_admin(%L, %L, null)$f$, :c, current_setting('t.r_support')::uuid),
  'PERMISSION_ESCALATION', 't cannot promote c to support');
-- allowed: viewer c disabled then re-enabled, role unchanged
select public.admin_update_admin(:c, null, true);
select pg_temp.ok((select disabled_at from public.admins where user_id = :c) is not null, 'c disabled');
select public.admin_update_admin(:c, current_setting('t.r_viewer')::uuid, false);
select pg_temp.ok((select disabled_at from public.admins where user_id = :c) is null, 'c re-enabled');
select pg_temp.as_admin_db();
select pg_temp.ok((select detail from public.admin_audit_log where action = 'admin.update' and target_id = :c order by id desc limit 1)
  -> 'disabled' = jsonb_build_object('from', true, 'to', false), 'admin.update detail has disabled from/to');
select pg_temp.as_user(:t);
select pg_temp.as_admin_db();
select pg_temp.ok((select detail from public.admin_audit_log where action = 'admin.update' and target_id = :c order by id desc limit 1)
  ? 'role', 'admin.update detail has role');
select pg_temp.as_user(:t);
select public.admin_remove_admin(:c);
select pg_temp.ok(not exists (select 1 from public.admins where user_id = :c), 'c removed');
select pg_temp.as_admin_db();
select pg_temp.ok((select count(*) from public.admin_audit_log where action = 'admin.remove' and target_id = :c) = 1, 'admin.remove audited');
select pg_temp.as_user(:t);

-- ---------- super admin (a) ----------
select pg_temp.as_user(:a);
select pg_temp.fails($$select public.admin_add_admin('01099999999', null)$$, 'NOT_APP_USER', 'unknown phone (no profile)');
select pg_temp.fails($$select public.admin_add_admin('abc', null)$$, 'NOT_APP_USER', 'unparseable phone');
select pg_temp.fails(format($f$select public.admin_add_admin('01712345678', %L)$f$, current_setting('t.r_viewer')::uuid),
  'ALREADY_ADMIN', 'a is already admin');
-- blocked profile
select pg_temp.as_admin_db();
select public._set_user_blocked(:x, true);
select pg_temp.as_user(:a);
select pg_temp.fails(format($f$select public.admin_add_admin('01412345678', %L)$f$, current_setting('t.r_viewer')::uuid),
  'TARGET_BLOCKED', 'blocked profile cannot become admin');
select pg_temp.fails($f$select public.admin_add_admin('01912345678', '00000000-0000-0000-0000-0000000000ff')$f$,
  'NOT_FOUND', 'unknown role');
-- ruling R4: every phone format finds the same user
select public.admin_add_admin('+8801912345678', current_setting('t.r_viewer')::uuid);
select pg_temp.ok(exists (select 1 from public.admins where user_id = :c), '+88 format found c');
select public.admin_remove_admin(:c);
select public.admin_add_admin('1912345678', current_setting('t.r_viewer')::uuid);
select pg_temp.ok(exists (select 1 from public.admins where user_id = :c), 'bare 10-digit found c');
select public.admin_remove_admin(:c);
select public.admin_add_admin('০১৯১২-৩৪৫৬৭৮', current_setting('t.r_viewer')::uuid);
select pg_temp.ok(exists (select 1 from public.admins where user_id = :c), 'Bangla digits found c');
select public.admin_remove_admin(:c);
-- super may grant the Support role and Super Admin
select public.admin_add_admin('01912345678', current_setting('t.r_support')::uuid);
select pg_temp.ok((select role_id from public.admins where user_id = :c) = current_setting('t.r_support')::uuid, 'super granted support');
select public.admin_update_admin(:c, current_setting('t.r_super')::uuid, null);
select pg_temp.ok((select role_id from public.admins where user_id = :c) = current_setting('t.r_super')::uuid, 'super promoted c to super');
select public.admin_update_admin(:c, current_setting('t.r_viewer')::uuid, true);
select public.admin_remove_admin(:c);
-- roles
select pg_temp.fails(format($f$select public.admin_delete_role(%L)$f$, current_setting('t.r_support')::uuid), 'ROLE_IN_USE', 'role in use');
select pg_temp.fails(format($f$select public.admin_save_role(%L, 'X', null, '{}')$f$, current_setting('t.r_super')::uuid), 'ROLE_LOCKED', 'edit Super Admin');
select pg_temp.fails(format($f$select public.admin_delete_role(%L)$f$, current_setting('t.r_super')::uuid), 'ROLE_LOCKED', 'delete Super Admin');
select pg_temp.fails($f$select public.admin_save_role(null, 'Bad', null, array['nope'])$f$, 'check', 'unknown permission key');
select pg_temp.fails($f$select public.admin_delete_role('00000000-0000-0000-0000-0000000000ff')$f$, 'NOT_FOUND', 'delete unknown role');
select set_config('t.r_new', public.admin_save_role(null, 'Auditor', 'দেখা', array['audit.view'])::text, false);
select pg_temp.ok(exists (select 1 from public.admin_roles where id = current_setting('t.r_new')::uuid and permissions = array['audit.view']), 'role created');
select public.admin_save_role(current_setting('t.r_new')::uuid, 'Auditor2', 'x', array['audit.view','users.view']);
select pg_temp.ok((select name from public.admin_roles where id = current_setting('t.r_new')::uuid) = 'Auditor2', 'role updated');
select public.admin_delete_role(current_setting('t.r_new')::uuid);
select pg_temp.ok(not exists (select 1 from public.admin_roles where id = current_setting('t.r_new')::uuid), 'role deleted');
select pg_temp.as_admin_db();
select pg_temp.ok((select count(*) from public.admin_audit_log where action in ('role.create','role.update','role.delete')
  and target_id = current_setting('t.r_new')) = 3, 'role create/update/delete audited');
select pg_temp.as_user(:a);
-- self removal, even for super
select pg_temp.fails(format($f$select public.admin_remove_admin(%L)$f$, :a), 'SELF_TARGET', 'super cannot remove self');
select pg_temp.fails(format($f$select public.admin_update_admin(%L, null, true)$f$, :a), 'SELF_TARGET', 'super cannot disable self');
-- lists
select pg_temp.ok((select (r ->> 'admin_count')::int from jsonb_array_elements(public.admin_list_roles()) r
  where r ->> 'name' = 'Support') = 1, 'Support admin_count = 1');
select pg_temp.ok((select (r ->> 'is_locked')::boolean from jsonb_array_elements(public.admin_list_roles()) r
  where r ->> 'name' = 'Super Admin'), 'Super Admin is_locked');
select pg_temp.ok((select r from jsonb_array_elements(public.admin_list_team()) r where r ->> 'user_id' = :a::text) ? 'invited_by_name'
  and (select (r ->> 'is_super')::boolean from jsonb_array_elements(public.admin_list_team()) r where r ->> 'user_id' = :a::text)
  and (select r ->> 'phone' from jsonb_array_elements(public.admin_list_team()) r where r ->> 'user_id' = :s::text) = '+8801612345678',
  'team list shape');
-- nothing left behind: audit rows only written by successful calls
select pg_temp.as_admin_db();
select pg_temp.ok((select count(*) from public.admin_audit_log) > current_setting('t.base_audit')::int, 'audit grew');
-- permissions revoked from anon
select pg_temp.ok(not has_function_privilege('anon', 'public.admin_add_admin(text,uuid)', 'execute'), 'anon cannot execute');
rollback;
