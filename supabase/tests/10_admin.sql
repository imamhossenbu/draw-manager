\ir _helpers.sql
set client_min_messages = warning;
\ir ../migrations/20261213000200_admin_guards.sql
reset client_min_messages;
\set a '''00000000-0000-0000-0000-00000000000a'''
\set b '''00000000-0000-0000-0000-00000000000b'''
\set c '''00000000-0000-0000-0000-00000000000c'''
\set m '''00000000-0000-0000-0000-0000000000a1'''
select pg_temp.new_user(:a, 'অ্যাডমিন', '01712345678');
select pg_temp.new_user(:b, 'রহিম', '01812990011');
select pg_temp.new_user(:c, 'সালমা', '01912345678');
select pg_temp.new_user(:m, 'মিলন', '01612345678');
create function pg_temp.as_service() returns void language plpgsql as $$
begin execute 'reset role'; execute 'set local role service_role'; end $$;
grant execute on function pg_temp.as_service() to authenticated;

-- ---------- seeds ----------
select pg_temp.as_admin_db();
select pg_temp.ok((select permissions from public.admin_roles where name = 'Super Admin' and is_locked)
  @> array['committees.view','users.view','users.reset_password','committees.block','committees.set_manager','broadcast','app_control','audit.view','admins.manage','users.block']
  and cardinality((select permissions from public.admin_roles where name = 'Super Admin')) = 10, 'Super Admin has all 10 permissions');
select pg_temp.ok((select count(*) from public.app_config) = 1, 'app_config has one row');
insert into public.admins (user_id, role_id) select :a, id from public.admin_roles where name = 'Super Admin';

-- ---------- is_admin / has_permission ----------
select pg_temp.as_user(:a);
select pg_temp.ok(public.is_admin(), 'a is admin');
select pg_temp.ok(public.has_permission('committees.block') and public.has_permission('admins.manage'), 'a has permissions');
select pg_temp.as_user(:b);
select pg_temp.ok(not public.is_admin(), 'b is not admin');
select pg_temp.ok(not public.has_permission('committees.block'), 'b has no permission');

-- ---------- app_config ----------
select pg_temp.ok((select count(*) from public.app_config) = 1, 'authenticated reads app_config');
select pg_temp.fails($$update public.app_config set maintenance = true$$, 'permission denied', 'b cannot write app_config');
select pg_temp.fails($$insert into public.app_config (id) values (2)$$, 'permission denied', 'b cannot insert app_config');
select pg_temp.as_user(:a);
select pg_temp.ok((select support_whatsapp is null and support_email is null from public.app_config), 'support columns exist');
select pg_temp.as_admin_db();
select pg_temp.as_user(:b);
select pg_temp.ok((select count(*) from public.admin_audit_log) = 0 and (select count(*) from public.admin_roles) >= 0, 'b sees no audit rows');
select pg_temp.fails($$insert into public.broadcasts (title, body, target) values ('x','y','all')$$, 'row-level security', 'b cannot broadcast');

-- ---------- committees: F (finished, m manages), R (running, b manages, m member) ----------
select pg_temp.as_user(:b);
select set_config('t.r', public.create_committee('চলমান', 1000, 'monthly_day', 10, '2027-01-10', 'exclude')::text, false);
select set_config('t.rcode', (select join_code from public.committees where id = current_setting('t.r')::uuid), false);
select set_config('t.rmb', (select id::text from public.committee_members where committee_id = current_setting('t.r')::uuid and user_id = :b), false);
select public.add_shares(current_setting('t.rmb')::uuid, 1);
select pg_temp.as_user(:m);
select set_config('t.mreq', public.request_join(current_setting('t.rcode'))::text, false);
select pg_temp.as_user(:b);
select public.respond_join_request(current_setting('t.mreq')::uuid, true, 1, null);
select public.start_committee(current_setting('t.r')::uuid);

select pg_temp.as_user(:m);
select set_config('t.f', public.create_committee('শেষ', 2000, 'monthly_day', 10, '2027-01-10', 'exclude')::text, false);
select set_config('t.fcode', (select join_code from public.committees where id = current_setting('t.f')::uuid), false);
select set_config('t.fmm', (select id::text from public.committee_members where committee_id = current_setting('t.f')::uuid and user_id = :m), false);
select public.add_shares(current_setting('t.fmm')::uuid, 1);
select pg_temp.fails($$select public.request_account_deletion()$$, 'SOLE_MANAGER', 'm manages a setup committee: blocked');
select pg_temp.as_user(:c);
select set_config('t.creq', public.request_join(current_setting('t.fcode'))::text, false);
select pg_temp.as_user(:m);
select public.respond_join_request(current_setting('t.creq')::uuid, true, 1, null);
select public.start_committee(current_setting('t.f')::uuid);
select pg_temp.fails($$select public.request_account_deletion()$$, 'SOLE_MANAGER', 'm manages a running committee: blocked');
select set_config('t.fr1', (select id::text from public.rounds where committee_id = current_setting('t.f')::uuid and number = 1), false);
select set_config('t.fs', (select id::text from public.shares where member_id = current_setting('t.fmm')::uuid limit 1), false);
select public.record_payment(current_setting('t.fr1')::uuid, current_setting('t.fs')::uuid, '2027-01-05', 'bkash', null, null);
select pg_temp.as_admin_db();
update public.committees set status = 'finished' where id = current_setting('t.f')::uuid;
insert into public.share_transfers (committee_id, share_id, from_member, to_member, by)
  select current_setting('t.f')::uuid, current_setting('t.fs')::uuid, current_setting('t.fmm')::uuid, mm.id, :m
  from public.committee_members mm where mm.committee_id = current_setting('t.f')::uuid and mm.user_id = :c;

-- ---------- deletion request ----------
select pg_temp.as_user(:m);
select pg_temp.ok(public.request_account_deletion() > now() + interval '29 days', 'finished-only manager may request (30 days)');
select pg_temp.ok((select count(*) from public.deletion_requests) = 1, 'm sees own request');
select pg_temp.as_user(:c);
select pg_temp.ok((select count(*) from public.deletion_requests) = 0, 'c does not see m''s request');
select pg_temp.fails($$select public.purge_due_accounts()$$, 'permission denied', 'authenticated cannot purge');
select pg_temp.as_user(:m);
select public.cancel_account_deletion();
select pg_temp.ok((select count(*) from public.deletion_requests) = 0, 'cancel removes request');
select public.request_account_deletion();

-- ---------- purge ----------
select pg_temp.as_admin_db();
select pg_temp.ok(public.purge_due_accounts() = 0, 'nothing due yet');
update public.deletion_requests set purge_after = now() - interval '1 day';
select pg_temp.ok(public.purge_due_accounts() = 1, 'purge removes 1 account');
select pg_temp.ok(not exists (select 1 from auth.users where id = :m), 'auth user gone');
select pg_temp.ok(not exists (select 1 from public.profiles where id = :m), 'profile gone');
select pg_temp.ok((select count(*) from public.committee_members where display_name = 'সাবেক সদস্য' and user_id is null and phone is null) = 2, 'm member rows anonymized');
select pg_temp.ok((select manager_id is null from public.committees where id = current_setting('t.f')::uuid), 'finished committee manager_id null');
select pg_temp.ok((select count(*) from public.rounds where committee_id = current_setting('t.f')::uuid) > 0
  and (select count(*) from public.payments where committee_id = current_setting('t.f')::uuid) = 1
  and (select count(*) from public.shares where committee_id = current_setting('t.f')::uuid) = 2, 'history intact');
select pg_temp.ok((select bool_and(by is null) and count(*) = 1 from public.share_transfers where committee_id = current_setting('t.f')::uuid), 'share_transfers.by nulled');
select pg_temp.ok((select count(*) from public.committee_members where committee_id = current_setting('t.r')::uuid) = 2, 'running committee still has both members');
select pg_temp.ok((select manager_id = :b from public.committees where id = current_setting('t.r')::uuid), 'running committee manager intact');

-- ---------- admin ops ----------
select pg_temp.as_user(:b);
select pg_temp.fails($$select public.admin_block_committee(current_setting('t.r')::uuid, true)$$, 'NOT_ADMIN', 'normal user cannot block');
select pg_temp.fails($$select public.admin_change_manager(current_setting('t.r')::uuid, '00000000-0000-0000-0000-00000000000c')$$, 'NOT_ADMIN', 'normal user cannot change manager');
select pg_temp.as_user(:a);
select public.admin_block_committee(current_setting('t.r')::uuid, true);
select pg_temp.as_admin_db();
select pg_temp.ok((select is_blocked from public.committees where id = current_setting('t.r')::uuid), 'admin blocked committee');
select pg_temp.ok((select count(*) from public.admin_audit_log where action = 'committee.block') = 1, 'block audited');
select pg_temp.as_user(:a);
select public.admin_block_committee(current_setting('t.r')::uuid, false);
select pg_temp.fails($$select public.admin_block_committee('00000000-0000-0000-0000-000000000999', true)$$, 'NOT_FOUND', 'unknown committee rejected');
-- c has no membership in R: change manager to c fails; to a non-member
select pg_temp.fails($$select public.admin_change_manager(current_setting('t.r')::uuid, '00000000-0000-0000-0000-00000000000c')$$, 'NOT_MEMBER', 'new manager must be an approved member');
select pg_temp.as_admin_db();
-- make c a member of R so the change is possible
insert into public.committee_members (committee_id, user_id, display_name, role, status)
  select current_setting('t.r')::uuid, :c, 'সালমা', 'member', 'approved';
select pg_temp.as_user(:a);
select public.admin_change_manager(current_setting('t.r')::uuid, '00000000-0000-0000-0000-00000000000c');
select pg_temp.as_admin_db();
select pg_temp.ok((select manager_id = :c from public.committees where id = current_setting('t.r')::uuid), 'manager changed');
select pg_temp.ok((select count(*) from public.admin_audit_log where action = 'committee.set_manager') = 1, 'change audited');
select pg_temp.as_user(:a);
select pg_temp.ok((select count(*) from public.admin_audit_log) = 3, 'a (audit.view) reads audit log');
select pg_temp.fails($$delete from public.admin_audit_log$$, 'permission denied', 'audit log is append-only');
select pg_temp.as_user(:b);
select pg_temp.fails($$select public.admin_block_committee(current_setting('t.r')::uuid, true)$$, 'NOT_ADMIN', 'still denied for b');
select pg_temp.as_user(:a);
select pg_temp.ok(public.admin_me() ->> 'role' = 'Super Admin', 'admin_me');

-- ================= fix round 1 =================
select pg_temp.new_user('00000000-0000-0000-0000-0000000000b1', 'পি', '01512345678');
select pg_temp.new_user('00000000-0000-0000-0000-0000000000b2', 'কিউ', '01412345678');
select pg_temp.new_user('00000000-0000-0000-0000-0000000000b3', 'লিমিটেড', '01312345678');
\set p '''00000000-0000-0000-0000-0000000000b1'''
\set q '''00000000-0000-0000-0000-0000000000b2'''
\set lim '''00000000-0000-0000-0000-0000000000b3'''
select pg_temp.as_admin_db();
insert into public.admin_roles (name, permissions) values ('Viewer', array['committees.view']);
insert into public.admins (user_id, role_id) select :lim, id from public.admin_roles where name = 'Viewer';
insert into public.admins (user_id, role_id) select :c, id from public.admin_roles where name = 'Super Admin';

-- permission gaps
select pg_temp.as_user(:lim);
select pg_temp.fails($$select public.admin_block_committee(current_setting('t.r')::uuid, true)$$, 'NO_PERMISSION', 'admin without committees.block denied');
select pg_temp.fails($$select public.admin_change_manager(current_setting('t.r')::uuid, '00000000-0000-0000-0000-00000000000b')$$, 'NO_PERMISSION', 'admin without set_manager denied');
select pg_temp.as_user(:b);
select pg_temp.fails($$insert into public.admins (user_id, role_id) select '00000000-0000-0000-0000-00000000000b', id from public.admin_roles where name = 'Super Admin'$$, 'permission denied', 'normal user cannot insert admins');
select pg_temp.fails($$insert into public.admin_roles (name, permissions) values ('x', '{}')$$, 'permission denied', 'normal user cannot insert admin_roles');
select pg_temp.as_user(:a);
select pg_temp.fails($$update public.admins set disabled_at = now()$$, 'permission denied', 'admins.manage cannot update admins directly');
select pg_temp.fails($$insert into public.admins (user_id, role_id) select '00000000-0000-0000-0000-00000000000b', id from public.admin_roles where name = 'Super Admin'$$, 'permission denied', 'admins.manage cannot insert admins directly');
select pg_temp.fails($$update public.admin_roles set permissions = '{}' where name = 'Viewer'$$, 'permission denied', 'cannot update admin_roles directly');
select pg_temp.fails($$update public.app_config set maintenance = true$$, 'permission denied', 'cannot update app_config directly');
select pg_temp.ok((select count(*) from public.admins) >= 2, 'admins still readable');

-- anon app_config
reset role;
set local role anon;
select pg_temp.ok((select min_version from public.app_config) is not null, 'anon reads min_version');
select pg_temp.fails($$select updated_by from public.app_config$$, 'permission denied', 'anon cannot read updated_by');
select pg_temp.fails($$select * from public.app_config$$, 'permission denied', 'anon cannot select *');
select pg_temp.as_admin_db();

-- purge scenario: p (audit row, pending request, setup + running memberships, manages a finished committee), q (normal), c? (not due), a last super admin? (a is not last: c is also Super Admin)
-- make a the only active Super Admin by disabling c
update public.admins set disabled_at = now() where user_id = :c;
insert into public.admin_audit_log (admin_id, action) values (:p, 'test.x');
-- p manages finished committee PF; member of running R (approved), setup committee S (approved + share), pending in S
insert into public.committees (name, installment, cadence, cadence_value, first_draw_date, join_code, status, manager_id)
  values ('PF', 100, 'monthly_day', 1, '2027-01-01', 'PFJOIN1', 'finished', :p), ('PS', 100, 'monthly_day', 1, '2027-01-01', 'PSJOIN1', 'setup', :b),
         ('PP', 100, 'monthly_day', 1, '2027-01-01', 'PPJOIN1', 'setup', :b);
insert into public.committee_members (committee_id, user_id, display_name, role, status)
  select id, :b, 'রহিম', 'member', 'approved' from public.committees where name = 'PF';
insert into public.committee_members (committee_id, user_id, display_name, role, status)
  select id, :p, 'পি', 'manager', 'approved' from public.committees where name = 'PF';
insert into public.committee_members (committee_id, user_id, display_name, role, status)
  select current_setting('t.r')::uuid, :p, 'পি', 'member', 'approved';
insert into public.committee_members (committee_id, user_id, display_name, role, status)
  select id, :p, 'পি', 'member', 'pending' from public.committees where name = 'PP';
insert into public.committee_members (committee_id, user_id, display_name, role, status)
  select id, :p, 'পি', 'member', 'approved' from public.committees where name = 'PS';
insert into public.committee_members (committee_id, user_id, display_name, role, status)
  select id, :q, 'কিউ', 'member', 'approved' from public.committees where name = 'PS';
insert into public.shares (committee_id, member_id, label)
  select m.committee_id, m.id, 'sp' from public.committee_members m join public.committees c on c.id = m.committee_id where c.name = 'PS' and m.user_id = :p;
insert into public.shares (committee_id, member_id, label)
  select m.committee_id, m.id, 'sq' from public.committee_members m join public.committees c on c.id = m.committee_id where c.name = 'PS' and m.user_id = :q;
insert into public.share_transfers (committee_id, share_id, from_member, to_member)
  select sp.committee_id, sp.id, sp.member_id, sq.member_id from public.shares sp, public.shares sq where sp.label = 'sp' and sq.label = 'sq';
insert into public.share_transfers (committee_id, share_id, from_member, to_member)
  select sq.committee_id, sq.id, sq.member_id, sp.member_id from public.shares sp, public.shares sq where sp.label = 'sp' and sq.label = 'sq';
insert into public.deletion_requests (user_id, purge_after) values (:p, now() - interval '1 day'), (:a, now() - interval '1 day');
select set_config('t.notif_before', (select count(*)::text from public.notifications where kind = 'manager_changed' and user_id = :b), false);
select pg_temp.ok(public.purge_due_accounts() = 1, 'purge: p purged, last Super Admin skipped, run completes');
select pg_temp.ok(exists (select 1 from auth.users where id = :a), 'last active Super Admin kept');
select pg_temp.ok(exists (select 1 from public.deletion_requests where user_id = :a), 'last Super Admin request stays');
select pg_temp.ok(not exists (select 1 from auth.users where id = :p) and exists (select 1 from auth.users where id = :q), 'p gone, q kept');
select pg_temp.ok((select count(*) from public.admin_audit_log where action = 'test.x' and admin_id is null) = 1, 'audit row kept with admin_id null');
select pg_temp.fails($$update public.admin_audit_log set action = 'y'$$, 'append-only', 'audit log still append-only');
select pg_temp.ok((select count(*) from public.notifications where kind = 'manager_changed' and user_id = :b)::text = current_setting('t.notif_before'), 'PF member b got no manager_changed notification on purge');
select pg_temp.ok(not exists (select 1 from public.committee_members m join public.committees c on c.id = m.committee_id where c.name in ('PS', 'PP') and m.display_name in ('পি', 'সাবেক সদস্য')), 'p setup/pending memberships deleted, not anonymized');
select pg_temp.ok(not exists (select 1 from public.shares where label = 'sp') and (select count(*) from public.shares where label = 'sq') = 1, 'p share gone, q share remains');
select pg_temp.ok((select count(*) from public.share_transfers where committee_id in (select id from public.committees where name = 'PS')) = 0, 'transfers referencing p gone');
select pg_temp.ok(exists (select 1 from public.committee_members m join public.committees c on c.id = m.committee_id where c.name = 'PS' and m.user_id = :q), 'q membership remains');
select pg_temp.ok((select count(*) from public.committee_members where committee_id = current_setting('t.r')::uuid and display_name = 'সাবেক সদস্য' and user_id is null) = 2, 'running membership anonymized (m and p)');
select pg_temp.ok((select count(*) from public.committee_members m join public.committees c on c.id = m.committee_id where c.name = 'PF' and m.display_name = 'সাবেক সদস্য') = 1, 'finished membership anonymized');

rollback;
