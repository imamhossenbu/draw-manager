\ir _helpers.sql
set client_min_messages = warning;
\ir ../migrations/20261213000200_admin_guards.sql
\ir ../migrations/20261213000300_admin_reads.sql
\ir ../migrations/20261213000400_admin_writes.sql
\ir ../migrations/20261213000500_broadcast.sql
reset client_min_messages;
\set a '''00000000-0000-0000-0000-00000000000a'''
\set s '''00000000-0000-0000-0000-0000000000a5'''
\set b '''00000000-0000-0000-0000-00000000000b'''
\set c '''00000000-0000-0000-0000-00000000000c'''
\set m '''00000000-0000-0000-0000-0000000000a1'''
\set x '''00000000-0000-0000-0000-0000000000a2'''
select pg_temp.new_user(:a, 'সুপার', '01712345678');
select pg_temp.new_user(:s, 'সাপোর্ট', '01612345678');
select pg_temp.new_user(:b, 'রহিম', '01812990011');
select pg_temp.new_user(:c, 'করিম', '01512345678');
select pg_temp.new_user(:m, 'মিলন', '01312345678');
select pg_temp.new_user(:x, 'ব্লকড', '01412345678');

-- ---------- seeds ----------
select pg_temp.as_admin_db();
insert into public.admin_roles (name, permissions) values ('Support', array['users.view']);
insert into public.admins (user_id, role_id) select :a, id from public.admin_roles where name = 'Super Admin';
insert into public.admins (user_id, role_id) select :s, id from public.admin_roles where name = 'Support';
-- the live database may already hold data: audiences are compared against counts from the same tables
select set_config('t.base_mgr', count(distinct c.manager_id)::text, false)
  from public.committees c join public.profiles p on p.id = c.manager_id
  where c.status in ('setup', 'running') and not p.is_blocked;

select pg_temp.as_user(:b);
select set_config('t.r', public.create_committee('টেস্ট চলমান', 1000, 'monthly_day', 10, '2027-01-10', 'exclude')::text, false);
select set_config('t.rcode', (select join_code from public.committees where id = current_setting('t.r')::uuid), false);
select set_config('t.rmb', (select id::text from public.committee_members where committee_id = current_setting('t.r')::uuid and user_id = :b), false);
select public.add_shares(current_setting('t.rmb')::uuid, 1);
select pg_temp.as_user(:m);
select set_config('t.mreq', public.request_join(current_setting('t.rcode'))::text, false);
select pg_temp.as_user(:x);
select set_config('t.xreq', public.request_join(current_setting('t.rcode'))::text, false);
select pg_temp.as_user(:b);
select public.respond_join_request(current_setting('t.mreq')::uuid, true, 1, null);
select public.respond_join_request(current_setting('t.xreq')::uuid, true, 1, null);
select public.start_committee(current_setting('t.r')::uuid);
select pg_temp.as_admin_db();
update public.profiles set is_blocked = true where id = :x;

-- ---------- audience ----------
-- expected counts are read as the db owner (RLS would hide rows from the admin's own selects)
select set_config('t.exp_all', count(*)::text, false) from public.profiles where not is_blocked;
select set_config('t.exp_mgr', count(distinct c.manager_id)::text, false)
  from public.committees c join public.profiles p on p.id = c.manager_id
  where c.status in ('setup', 'running') and not p.is_blocked;
select pg_temp.as_user(:a);
select pg_temp.ok(public.admin_broadcast_audience('all', null) = current_setting('t.exp_all')::int,
  'all = every profile that is not blocked');
select pg_temp.ok(public.admin_broadcast_audience('managers', null) = current_setting('t.exp_mgr')::int, 'managers matches the table');
select pg_temp.ok(public.admin_broadcast_audience('managers', null) = current_setting('t.base_mgr')::int + 1, 'managers grew by b');
select pg_temp.ok(public.admin_broadcast_audience('committees', array[current_setting('t.r')::uuid]) = 2,
  'committees [running] = b and m, blocked x excluded');
select pg_temp.fails($$select public.admin_broadcast_audience('committees', '{}')$$, 'BAD_TARGET', 'empty committee list');
select pg_temp.fails($$select public.admin_broadcast_audience('committees', null)$$, 'BAD_TARGET', 'null committee list');
select pg_temp.fails($$select public.admin_broadcast_audience('everyone', null)$$, 'BAD_TARGET', 'unknown target');

-- ---------- pick committees ----------
select pg_temp.ok(jsonb_array_length(public.admin_pick_committees('টেস্ট চলমান')) >= 1, 'pick finds by name');
select pg_temp.ok((public.admin_pick_committees(current_setting('t.rcode')) -> 0 ->> 'id') = current_setting('t.r'), 'pick finds by join code');
select pg_temp.ok(jsonb_array_length(public.admin_pick_committees('%')) = 0, 'pick: % is not a wildcard');
select pg_temp.ok(jsonb_array_length(public.admin_pick_committees(null)) <= 20, 'pick is capped at 20');

-- ---------- send ----------
select pg_temp.as_admin_db();
select set_config('t.base_n', count(*)::text, false) from public.notifications where kind = 'broadcast';
select set_config('t.c_unread', count(*)::text, false) from public.notifications where user_id = :c and read_at is null;
select pg_temp.as_user(:a);
select set_config('t.res', public.admin_send_broadcast('ঘোষণা', 'নতুন আপডেট এসেছে', 'all', null)::text, false);
select pg_temp.as_admin_db();
select pg_temp.ok((current_setting('t.res')::jsonb ->> 'sent_count')::int = (select count(*) from public.profiles where not is_blocked),
  'send returns audience count');
select pg_temp.ok((select count(*) from public.notifications where kind = 'broadcast') - current_setting('t.base_n')::int
  = (select count(*) from public.profiles where not is_blocked), 'one notification per recipient');
select pg_temp.ok(not exists (select 1 from public.notifications where user_id = :x and kind = 'broadcast'), 'blocked x got nothing');
select pg_temp.ok(exists (select 1 from public.notifications where user_id = :c and kind = 'broadcast' and committee_id is null
  and data ->> 'title' = 'ঘোষণা' and data ->> 'body' = 'নতুন আপডেট এসেছে'
  and data ->> 'broadcast_id' = current_setting('t.res')::jsonb ->> 'id'), 'c notification shape');
select pg_temp.ok((select sent_count from public.broadcasts where id = (current_setting('t.res')::jsonb ->> 'id')::uuid)
  = (current_setting('t.res')::jsonb ->> 'sent_count')::int, 'broadcasts.sent_count matches');
select pg_temp.ok((select sent_at is not null and created_by = :a::uuid and target = 'all' from public.broadcasts
  where id = (current_setting('t.res')::jsonb ->> 'id')::uuid), 'broadcasts row sent');
select pg_temp.ok((select detail from public.admin_audit_log where action = 'broadcast.send' order by id desc limit 1)
  = jsonb_build_object('target', 'all', 'count', (current_setting('t.res')::jsonb ->> 'sent_count')::int), 'audit broadcast.send');

select pg_temp.as_user(:a);
select set_config('t.res2', public.admin_send_broadcast('শুধু একটা', 'বার্তা', 'committees', array[current_setting('t.r')::uuid])::text, false);
select pg_temp.ok((current_setting('t.res2')::jsonb ->> 'sent_count')::int = 2, 'committees send count 2');
select pg_temp.fails($$select public.admin_send_broadcast('ক', 'খ', 'committees', '{}')$$, 'BAD_TARGET', 'send bad target');
select pg_temp.as_admin_db();
-- a committee with nobody left to notify -> NO_AUDIENCE
update public.committee_members set status = 'removed' where committee_id = current_setting('t.r')::uuid and user_id <> :b;
update public.profiles set is_blocked = true where id = :b;
select pg_temp.as_user(:a);
select pg_temp.fails(format($f$select public.admin_send_broadcast('ক', 'খ', 'committees', array[%L::uuid])$f$, current_setting('t.r')),
  'NO_AUDIENCE', 'empty audience');
select pg_temp.as_admin_db();
update public.profiles set is_blocked = false where id = :b;

-- ---------- list ----------
-- now() is fixed inside one transaction, so push the first broadcast back to make the order testable
select pg_temp.as_admin_db();
update public.broadcasts set sent_at = now() - interval '1 hour' where id = (current_setting('t.res')::jsonb ->> 'id')::uuid;
select pg_temp.as_user(:a);
select pg_temp.ok((public.admin_list_broadcasts() ->> 'total')::int >= 2, 'list total');
select pg_temp.ok((public.admin_list_broadcasts(1, 0) -> 'rows' -> 0 ->> 'title') = 'শুধু একটা', 'newest first');
select pg_temp.ok((public.admin_list_broadcasts(1, 0) -> 'rows' -> 0 ->> 'committee_count')::int = 1, 'committee_count');
select pg_temp.ok((public.admin_list_broadcasts(1, 0) -> 'rows' -> 0 ->> 'created_by_name') = 'সুপার', 'created_by_name');
select pg_temp.ok(jsonb_array_length(public.admin_list_broadcasts(0, 0) -> 'rows') = 1, 'limit clamps to 1');

-- ---------- permissions ----------
select pg_temp.as_user(:s);
select pg_temp.fails($$select public.admin_broadcast_audience('all', null)$$, 'NO_PERMISSION', 's audience');
select pg_temp.fails($$select public.admin_pick_committees('ক')$$, 'NO_PERMISSION', 's pick');
select pg_temp.fails($$select public.admin_send_broadcast('ক', 'খ', 'all', null)$$, 'NO_PERMISSION', 's send');
select pg_temp.fails($$select public.admin_list_broadcasts()$$, 'NO_PERMISSION', 's list');
select pg_temp.as_user(:c);
select pg_temp.fails($$select public.admin_send_broadcast('ক', 'খ', 'all', null)$$, 'NOT_ADMIN', 'c send');
select pg_temp.fails($$select public.admin_list_broadcasts()$$, 'NOT_ADMIN', 'c list');

-- ---------- mark all read ----------
select pg_temp.as_admin_db();
select set_config('t.m_unread', count(*)::text, false) from public.notifications where user_id = :m and read_at is null;
select pg_temp.as_user(:c);
select public.mark_all_notifications_read();
select pg_temp.as_admin_db();
select pg_temp.ok((select count(*) from public.notifications where user_id = :c and read_at is null) = 0, 'c unread is 0');
select pg_temp.ok((select count(*) from public.notifications where user_id = :m and read_at is null) = current_setting('t.m_unread')::int
  and current_setting('t.m_unread')::int >= 1, 'm unread untouched');
select pg_temp.as_admin_db();
select pg_temp.fails($$select public.mark_all_notifications_read()$$, 'NOT_AUTH', 'anonymous mark all');
rollback;
