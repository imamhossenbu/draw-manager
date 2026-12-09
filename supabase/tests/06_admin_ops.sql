\ir _helpers.sql
\set a '''00000000-0000-0000-0000-00000000000a'''
\set b '''00000000-0000-0000-0000-00000000000b'''
\set d '''00000000-0000-0000-0000-00000000000d'''
\set e '''00000000-0000-0000-0000-00000000000e'''
\set f '''00000000-0000-0000-0000-00000000000f'''
\set g '''00000000-0000-0000-0000-000000000011'''
\set h '''00000000-0000-0000-0000-000000000012'''
select pg_temp.new_user(:a, 'করিম', '01712345678');
select pg_temp.new_user(:b, 'রহিম', '01812990011');
select pg_temp.new_user(:d, 'বাইরের', '01612345678');
select pg_temp.new_user(:e, 'এ', '01512345671');
select pg_temp.new_user(:f, 'এফ', '01512345672');
select pg_temp.new_user(:g, 'জি', '01512345673');
select pg_temp.new_user(:h, 'এইচ', '01512345674');

-- ---------- setup ----------
select pg_temp.as_user(:a);
select set_config('t.c', public.create_committee('মাসিক ৫০০০', 5000, 'monthly_day', 10, '2027-01-10', 'exclude')::text, false);
select set_config('t.c2', public.create_committee('অন্য ক', 1000, 'monthly_day', 10, '2027-01-10', 'exclude')::text, false);
select set_config('t.ma', (select id::text from public.committee_members where committee_id = current_setting('t.c')::uuid and user_id = :a), false);
select public.add_shares(current_setting('t.ma')::uuid, 2);
select set_config('t.code', (select join_code from public.committees where id = current_setting('t.c')::uuid), false);
select set_config('t.code2', (select join_code from public.committees where id = current_setting('t.c2')::uuid), false);
select set_config('t.off', public.add_offline_member(current_setting('t.c')::uuid, 'অফলাইন', null, 1)::text, false);
select pg_temp.as_user(:d);
select set_config('t.cd', public.create_committee('ডি-র', 1000, 'monthly_day', 10, '2027-01-10', 'exclude')::text, false);
select set_config('t.coded', (select join_code from public.committees where id = current_setting('t.cd')::uuid), false);

-- b, e, f, g join c ; h joins c and c2 (both a's) ; f also joins cd (d's)
select pg_temp.as_user(:b); select set_config('t.rb', public.request_join(current_setting('t.code'))::text, false);
select pg_temp.as_user(:e); select set_config('t.re', public.request_join(current_setting('t.code'))::text, false);
select pg_temp.as_user(:f); select set_config('t.rf', public.request_join(current_setting('t.code'))::text, false);
select set_config('t.rfd', public.request_join(current_setting('t.coded'))::text, false);
select pg_temp.as_user(:g); select set_config('t.rg', public.request_join(current_setting('t.code'))::text, false);
select pg_temp.as_user(:h); select set_config('t.rh', public.request_join(current_setting('t.code'))::text, false);
select set_config('t.rh2', public.request_join(current_setting('t.code2'))::text, false);
select pg_temp.as_user(:d);
select public.respond_join_request(current_setting('t.rfd')::uuid, true, 1, null);
select pg_temp.as_user(:a);
select public.respond_join_request(current_setting('t.rb')::uuid, true, 2, null);
select public.respond_join_request(current_setting('t.re')::uuid, true, 1, null);
select public.respond_join_request(current_setting('t.rf')::uuid, true, 1, null);
select public.respond_join_request(current_setting('t.rg')::uuid, true, 1, null);
select public.respond_join_request(current_setting('t.rh')::uuid, true, 1, null);
select public.respond_join_request(current_setting('t.rh2')::uuid, true, 1, null);
select set_config('t.mb', (select id::text from public.committee_members where committee_id = current_setting('t.c')::uuid and user_id = :b), false);
select set_config('t.me', (select id::text from public.committee_members where committee_id = current_setting('t.c')::uuid and user_id = :e), false);
select set_config('t.s1', (select id::text from public.shares where committee_id = current_setting('t.c')::uuid and label = 'করিম-১'), false);
select set_config('t.s2', (select id::text from public.shares where committee_id = current_setting('t.c')::uuid and label = 'করিম-২'), false);
select set_config('t.sb', (select id::text from public.shares where member_id = current_setting('t.mb')::uuid order by label limit 1), false);

-- ---------- reset rule (setup phase, before anything else changes) ----------
select pg_temp.ok(public.can_manager_reset_password(current_setting('t.c')::uuid, :e) is true, 'reset: only here, unverified -> true');
select pg_temp.ok(public.can_manager_reset_password(current_setting('t.c')::uuid, :f) is false, 'reset: also in another manager committee -> false');
select pg_temp.ok(public.can_manager_reset_password(current_setting('t.c')::uuid, :h) is true, 'reset: also in committee of the same manager -> true');
select pg_temp.ok(public.can_manager_reset_password(current_setting('t.c')::uuid, :a) is false, 'reset: self -> false');
select pg_temp.ok(public.can_manager_reset_password(current_setting('t.c')::uuid, :d) is false, 'reset: not a member -> false');
select pg_temp.as_admin_db();
update public.profiles set email_verified = true where id = :g;
select pg_temp.as_user(:a);
select pg_temp.ok(public.can_manager_reset_password(current_setting('t.c')::uuid, :g) is false, 'reset: email verified -> false');
select pg_temp.as_user(:b);
select pg_temp.ok(public.can_manager_reset_password(current_setting('t.c')::uuid, :e) is false, 'reset: caller not manager -> false');
select pg_temp.as_user(:d);
select pg_temp.ok(public.can_manager_reset_password(current_setting('t.c')::uuid, :e) is false, 'reset: outsider caller -> false');
-- d manages cd only: another committee's manager cannot reset c's member, and a non-member target is false
select pg_temp.ok(public.can_manager_reset_password(current_setting('t.cd')::uuid, :e) is false, 'reset: manager of another committee, non-member target -> false');
select pg_temp.ok(public.can_manager_reset_password(current_setting('t.c')::uuid, :e) is false, 'reset: manager of another committee, target in c -> false');
-- admin members and blocked committees
select pg_temp.as_admin_db();
insert into public.admin_roles (name, permissions) values ('T-role', '{}');
insert into public.admins (user_id, role_id) select :e, id from public.admin_roles where name = 'T-role';
select pg_temp.as_user(:a);
select pg_temp.ok(public.can_manager_reset_password(current_setting('t.c')::uuid, :e) is false, 'reset: target is an admin -> false');
select pg_temp.as_admin_db();
delete from public.admins where user_id = :e;
update public.committees set is_blocked = true where id = current_setting('t.c')::uuid;
select pg_temp.as_user(:a);
select pg_temp.ok(public.can_manager_reset_password(current_setting('t.c')::uuid, :e) is false, 'reset: blocked committee -> false');
select pg_temp.as_admin_db();
update public.committees set is_blocked = false where id = current_setting('t.c')::uuid;
select pg_temp.as_user(:a);
select pg_temp.ok(public.can_manager_reset_password(current_setting('t.c')::uuid, :e) is true, 'reset: allowed case still true');

-- ---------- start, one draw ----------
select pg_temp.as_user(:a);
select public.start_committee(current_setting('t.c')::uuid);
select set_config('t.r1', (select id::text from public.rounds where committee_id = current_setting('t.c')::uuid and number = 1), false);
select set_config('t.r2', (select id::text from public.rounds where committee_id = current_setting('t.c')::uuid and number = 2), false);
select pg_temp.as_admin_db();
update public.rounds set scheduled_date = (now() at time zone 'Asia/Dhaka')::date where committee_id = current_setting('t.c')::uuid;
select pg_temp.as_user(:a);
select public.record_payments_bulk(current_setting('t.r1')::uuid, array[current_setting('t.s1')::uuid], '2027-01-05', 'cash');
select set_config('t.w1', public.draw_round(current_setting('t.r1')::uuid)::text, false);
select pg_temp.ok(current_setting('t.w1')::uuid = current_setting('t.s1')::uuid, 'winner is s1 (only payer)');

-- ---------- transfer_share ----------
select pg_temp.fails($$select public.transfer_share(current_setting('t.s1')::uuid, current_setting('t.ma')::uuid)$$, 'SAME_MEMBER', 'transfer to same member');
select pg_temp.fails($$select public.transfer_share(current_setting('t.s1')::uuid, gen_random_uuid())$$, 'NOT_MEMBER', 'transfer to unknown member');
select pg_temp.as_user(:b);
select pg_temp.fails($$select public.transfer_share(current_setting('t.s1')::uuid, current_setting('t.mb')::uuid)$$, 'NOT_MANAGER', 'member cannot transfer');
select pg_temp.as_user(:a);
-- a member of another committee (approved there, not here)
select pg_temp.as_admin_db();
select set_config('t.mother', (select id::text from public.committee_members where committee_id = current_setting('t.cd')::uuid and user_id = :f), false);
select pg_temp.as_user(:a);
select pg_temp.fails($$select public.transfer_share(current_setting('t.s1')::uuid, current_setting('t.mother')::uuid)$$, 'NOT_MEMBER', 'target in another committee');
select pg_temp.as_admin_db();
update public.committee_members set status = 'removed' where id = current_setting('t.me')::uuid;
select pg_temp.as_user(:a);
select pg_temp.fails($$select public.transfer_share(current_setting('t.s1')::uuid, current_setting('t.me')::uuid)$$, 'NOT_MEMBER', 'target not approved');
select pg_temp.as_admin_db();
update public.committee_members set status = 'approved' where id = current_setting('t.me')::uuid;
select pg_temp.as_user(:a);
select public.transfer_share(current_setting('t.s1')::uuid, current_setting('t.mb')::uuid);
select pg_temp.ok((select member_id = current_setting('t.mb')::uuid and label = 'করিম-১' from public.shares where id = current_setting('t.s1')::uuid), 'share moved, label unchanged');
select pg_temp.ok((select winner_member_id = current_setting('t.ma')::uuid and winner_share_id = current_setting('t.s1')::uuid from public.rounds where id = current_setting('t.r1')::uuid), 'round keeps old winner_member_id');
select pg_temp.ok((select count(*) = 1 and bool_and(from_member = current_setting('t.ma')::uuid and to_member = current_setting('t.mb')::uuid and by = :a and committee_id = current_setting('t.c')::uuid) from public.share_transfers where share_id = current_setting('t.s1')::uuid), 'share_transfers row');
-- to an offline member
select public.transfer_share(current_setting('t.s2')::uuid, current_setting('t.off')::uuid);
select pg_temp.ok((select member_id = current_setting('t.off')::uuid from public.shares where id = current_setting('t.s2')::uuid), 'transfer to offline member ok');
select pg_temp.as_user(:b);
select pg_temp.ok((select count(*) = 2 from public.share_transfers), 'member sees committee transfers');
select pg_temp.fails($$insert into public.share_transfers (committee_id, share_id, from_member, to_member, by) values (current_setting('t.c')::uuid, current_setting('t.s1')::uuid, current_setting('t.ma')::uuid, current_setting('t.mb')::uuid, auth.uid())$$, 'permission denied', 'no direct insert');
select pg_temp.as_user(:d);
select pg_temp.ok((select count(*) = 0 from public.share_transfers), 'outsider sees no transfers');

-- ---------- block ----------
select pg_temp.as_user(:a);
select pg_temp.fails($$select public.set_committee_blocked(current_setting('t.c')::uuid, true)$$, 'permission denied', 'authenticated cannot block');
select pg_temp.as_admin_db();
select public.set_committee_blocked(current_setting('t.c')::uuid, true);
select pg_temp.ok((select is_blocked from public.committees where id = current_setting('t.c')::uuid), 'blocked');
select pg_temp.as_user(:a);
select pg_temp.fails($$select public.draw_round(current_setting('t.r2')::uuid)$$, 'COMMITTEE_BLOCKED', 'blocked: draw');
select pg_temp.fails($$select public.record_payment(current_setting('t.r2')::uuid, current_setting('t.s2')::uuid, '2027-01-05', 'cash')$$, 'COMMITTEE_BLOCKED', 'blocked: record_payment');
select pg_temp.fails($$select public.transfer_share(current_setting('t.s2')::uuid, current_setting('t.mb')::uuid)$$, 'COMMITTEE_BLOCKED', 'blocked: transfer');
select pg_temp.ok((select count(*) = 1 from public.committees where id = current_setting('t.c')::uuid), 'blocked: select still works');
select pg_temp.as_user(:d);
select pg_temp.fails($$select public.request_join(current_setting('t.code'))$$, 'COMMITTEE_BLOCKED', 'blocked: request_join');
select pg_temp.as_admin_db();
select public.set_committee_blocked(current_setting('t.c')::uuid, false);
select pg_temp.ok(not (select is_blocked from public.committees where id = current_setting('t.c')::uuid), 'unblocked');
select pg_temp.as_user(:a);
select pg_temp.ok(public.record_payment(current_setting('t.r2')::uuid, current_setting('t.s2')::uuid, '2027-01-05', 'cash') is not null, 'unblocked: payment works');

-- ---------- admin_set_manager ----------
select pg_temp.fails($$select public.admin_set_manager(current_setting('t.c')::uuid, current_setting('t.mb')::uuid)$$, 'permission denied', 'authenticated cannot set manager');
select pg_temp.as_admin_db();
select pg_temp.fails($$select public.admin_set_manager(current_setting('t.c')::uuid, current_setting('t.off')::uuid)$$, 'NOT_MEMBER', 'offline cannot be manager');
select pg_temp.fails($$select public.admin_set_manager(current_setting('t.c')::uuid, current_setting('t.mother')::uuid)$$, 'NOT_MEMBER', 'member of other committee cannot be manager');
update public.committee_members set status = 'removed' where id = current_setting('t.me')::uuid;
select pg_temp.fails($$select public.admin_set_manager(current_setting('t.c')::uuid, current_setting('t.me')::uuid)$$, 'NOT_MEMBER', 'non-approved cannot be manager');
select public.admin_set_manager(current_setting('t.c')::uuid, current_setting('t.mb')::uuid);
select pg_temp.ok((select manager_id = :b from public.committees where id = current_setting('t.c')::uuid), 'committees.manager_id changed');
select pg_temp.ok((select role = 'manager' from public.committee_members where id = current_setting('t.mb')::uuid), 'new manager role');
select pg_temp.ok((select role = 'member' from public.committee_members where id = current_setting('t.ma')::uuid), 'old manager now member');
select pg_temp.ok((select count(*) = 1 from public.committee_members where committee_id = current_setting('t.c')::uuid and role = 'manager'), 'exactly one manager');
select pg_temp.as_user(:b);
select pg_temp.ok(public.is_committee_manager(current_setting('t.c')::uuid), 'b is manager now');
select pg_temp.as_user(:a);
select pg_temp.fails($$select public.transfer_share(current_setting('t.s2')::uuid, current_setting('t.ma')::uuid)$$, 'NOT_MANAGER', 'old manager lost rights');

rollback;
