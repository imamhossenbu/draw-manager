\ir _helpers.sql
\set a '''00000000-0000-0000-0000-00000000000a'''
\set b '''00000000-0000-0000-0000-00000000000b'''
\set c '''00000000-0000-0000-0000-00000000000c'''
\set d '''00000000-0000-0000-0000-00000000000d'''
select pg_temp.new_user(:a, 'করিম', '01712345678');
select pg_temp.new_user(:b, 'রহিম', '01812990011');
select pg_temp.new_user(:c, 'সালমা', '01912345678');
select pg_temp.new_user(:d, 'বাইরের', '01612345678');

-- ---------- create_committee ----------
select pg_temp.as_user(:a);
select set_config('t.c', public.create_committee('মাসিক ৫০০০', 5000, 'monthly_day', 10, '2027-01-10', 'exclude')::text, false);
select pg_temp.ok((select manager_id from public.committees where id = current_setting('t.c')::uuid) = :a, 'creator is manager_id');
select pg_temp.ok((select join_code ~ '^DRW-[A-Z0-9]{4}$' from public.committees where id = current_setting('t.c')::uuid), 'join code format');
select pg_temp.ok((select status from public.committees where id = current_setting('t.c')::uuid) = 'setup', 'status setup');
select pg_temp.ok((select role = 'manager' and status = 'approved' and display_name = 'করিম' from public.committee_members where committee_id = current_setting('t.c')::uuid and user_id = :a), 'creator is approved manager member with profile name');
select pg_temp.ok((select count(*) from public.shares where committee_id = current_setting('t.c')::uuid) = 0, 'creator starts with 0 shares');
select pg_temp.ok(public.is_committee_member(current_setting('t.c')::uuid), 'a is member');
select pg_temp.ok(public.is_committee_manager(current_setting('t.c')::uuid), 'a is manager');
select pg_temp.fails($$select public.create_committee('x', 0, 'monthly_day', 10, '2027-01-10', 'exclude')$$, 'INVALID_AMOUNT', 'zero installment');
select pg_temp.fails($$select public.create_committee('x', 100, 'monthly_day', 32, '2027-01-10', 'exclude')$$, 'INVALID_CADENCE', 'monthly day 32');
select pg_temp.fails($$select public.create_committee('x', 100, 'every_n_days', 0, '2027-01-10', 'exclude')$$, 'INVALID_CADENCE', 'every 0 days');
select pg_temp.fails($$select public.create_committee('  ', 100, 'monthly_day', 10, '2027-01-10', 'exclude')$$, 'INVALID_NAME', 'empty name');
select set_config('t.code', (select join_code from public.committees where id = current_setting('t.c')::uuid), false);

-- ---------- preview / request_join ----------
select pg_temp.as_user(:b);
select pg_temp.ok((select name = 'মাসিক ৫০০০' and manager_name = 'করিম' and installment = 5000 and status = 'setup'
  from public.preview_join_code('  ' || lower(current_setting('t.code')) || ' ')), 'preview: trimmed, case-insensitive');
select pg_temp.fails($$select * from public.preview_join_code('DRW-XXXX')$$, 'INVALID_CODE', 'preview unknown code');
select set_config('t.breq', public.request_join(lower(current_setting('t.code')))::text, false);
select pg_temp.ok((select status = 'pending' and user_id = :b and display_name = 'রহিম' from public.committee_members where id = current_setting('t.breq')::uuid), 'b pending');
select pg_temp.fails($$select public.request_join(current_setting('t.code'))$$, 'ALREADY_MEMBER', 'second request');
select pg_temp.fails($$select public.request_join('DRW-XXXX')$$, 'INVALID_CODE', 'unknown code');
select pg_temp.ok(not public.is_committee_member(current_setting('t.c')::uuid), 'pending b is not member');
-- RLS: pending b
select pg_temp.ok((select count(*) from public.committee_members) = 1, 'pending b sees own member row only');
select pg_temp.ok((select count(*) from public.committees where name = 'মাসিক ৫০০০') = 1, 'pending b sees committee name');
select pg_temp.ok((select count(*) from public.shares) = 0, 'pending b sees 0 shares');

-- ---------- manager guards ----------
select pg_temp.as_user(:c);
select pg_temp.fails($$select public.respond_join_request(current_setting('t.breq')::uuid, true, 1, null)$$, 'NOT_MANAGER', 'non-manager respond');
select pg_temp.fails($$select * from public.pending_join_requests(current_setting('t.c')::uuid)$$, 'NOT_MANAGER', 'non-manager list requests');
select pg_temp.fails($$select public.add_offline_member(current_setting('t.c')::uuid, 'x', null, 1)$$, 'NOT_MANAGER', 'non-manager add offline');
select pg_temp.fails($$select public.regenerate_join_code(current_setting('t.c')::uuid)$$, 'NOT_MANAGER', 'non-manager regenerate');
select pg_temp.fails($$select public.update_committee(current_setting('t.c')::uuid, 'x', 'warn')$$, 'NOT_MANAGER', 'non-manager update');
select pg_temp.fails($$select public.delete_committee(current_setting('t.c')::uuid)$$, 'NOT_MANAGER', 'non-manager delete');
select pg_temp.fails($$select public.set_archived(current_setting('t.c')::uuid, true)$$, 'NOT_MANAGER', 'non-manager archive');

-- ---------- offline member + link ----------
select pg_temp.as_user(:a);
select set_config('t.off', public.add_offline_member(current_setting('t.c')::uuid, 'রহিম', '01812990011', 1)::text, false);
select pg_temp.ok((select user_id is null and status = 'approved' and role = 'member' from public.committee_members where id = current_setting('t.off')::uuid) and (select phone from public.committee_member_contacts(current_setting('t.c')::uuid) where member_id = current_setting('t.off')::uuid) = '+8801812990011', 'offline member phone normalized');
select pg_temp.ok((select label from public.shares where member_id = current_setting('t.off')::uuid) = 'রহিম', 'single share label = display_name');
select pg_temp.fails($$select public.add_offline_member(current_setting('t.c')::uuid, '  ', null, 1)$$, 'INVALID_NAME', 'offline empty name');
select pg_temp.ok((select offline_match_name = 'রহিম' and offline_match_id = current_setting('t.off')::uuid and member_id = current_setting('t.breq')::uuid
  from public.pending_join_requests(current_setting('t.c')::uuid)), 'pending request matches offline member by phone');
select pg_temp.fails($$select public.respond_join_request(current_setting('t.breq')::uuid, true, 0, current_setting('t.c')::uuid)$$, 'NOT_MEMBER', 'link target must be a member row');
select public.respond_join_request(current_setting('t.breq')::uuid, true, 0, current_setting('t.off')::uuid);
select pg_temp.ok((select user_id = :b and status = 'approved' and display_name = 'রহিম' from public.committee_members where id = current_setting('t.off')::uuid), 'offline row linked to b');
select pg_temp.ok((select count(*) from public.shares where member_id = current_setting('t.off')::uuid) = 1, 'linked member keeps shares');
select pg_temp.ok((select count(*) from public.committee_members where id = current_setting('t.breq')::uuid) = 0, 'pending row deleted');
select pg_temp.ok((select count(*) from public.committee_members where committee_id = current_setting('t.c')::uuid and user_id = :b) = 1, 'b has exactly one row');
select pg_temp.fails($$select public.respond_join_request(current_setting('t.off')::uuid, true, 1, null)$$, 'NOT_MEMBER', 'respond on non-pending row');
-- b is now a member and sees shares
select pg_temp.as_user(:b);
select pg_temp.ok(public.is_committee_member(current_setting('t.c')::uuid), 'b is member after link');
select pg_temp.ok((select count(*) from public.shares) = 1, 'b sees shares');
select pg_temp.ok((select count(*) from public.committee_members) = 2, 'b sees all members');

-- link must be same committee and unlinked
select pg_temp.as_user(:c);
select set_config('t.creq', public.request_join(current_setting('t.code'))::text, false);
select pg_temp.as_user(:a);
select pg_temp.fails($$select public.respond_join_request(current_setting('t.creq')::uuid, true, 0, current_setting('t.off')::uuid)$$, 'NOT_MEMBER', 'link target already has user');
select pg_temp.fails($$select public.respond_join_request(current_setting('t.creq')::uuid, true, 0, (select id from public.committee_members where user_id = auth.uid() and committee_id = current_setting('t.c')::uuid))$$, 'NOT_MEMBER', 'cannot link the manager row');
-- other committee's offline row
select set_config('t.c2', public.create_committee('অন্য', 100, 'every_n_days', 7, '2027-02-01', 'warn')::text, false);
select set_config('t.off2', public.add_offline_member(current_setting('t.c2')::uuid, 'অফলাইন', null, 1)::text, false);
select pg_temp.fails($$select public.respond_join_request(current_setting('t.creq')::uuid, true, 0, current_setting('t.off2')::uuid)$$, 'NOT_MEMBER', 'link from other committee');
select public.respond_join_request(current_setting('t.creq')::uuid, true, 2, null);
select pg_temp.ok((select array_agg(label order by label) from public.shares s join public.committee_members m on m.id = s.member_id where m.user_id = :c and m.committee_id = current_setting('t.c')::uuid) = array['সালমা-১','সালমা-২'], 'approve with 2 shares -> numbered labels');

-- ---------- shares ----------
select set_config('t.am', (select id::text from public.committee_members where user_id = :a and committee_id = current_setting('t.c')::uuid), false);
select pg_temp.ok(public.add_shares(current_setting('t.am')::uuid, 2) = 2, 'add_shares returns new total');
select pg_temp.ok((select array_agg(label order by label) from public.shares where member_id = current_setting('t.am')::uuid) = array['করিম-১','করিম-২'], 'bangla labels করিম-১, করিম-২');
-- 1 -> 2 relabel
select pg_temp.ok(public.add_shares(current_setting('t.off')::uuid, 1) = 2, 'second share total');
select pg_temp.ok((select array_agg(label order by label) from public.shares where member_id = current_setting('t.off')::uuid) = array['রহিম-১','রহিম-২'], 'first share relabelled -১');
select pg_temp.fails($$select public.add_shares(current_setting('t.am')::uuid, 0)$$, 'INVALID_COUNT', 'zero count');
select set_config('t.sh', (select id::text from public.shares where member_id = current_setting('t.am')::uuid and label = 'করিম-২'), false);
select public.rename_share(current_setting('t.sh')::uuid, '  বড় করিম ');
select pg_temp.ok((select label from public.shares where id = current_setting('t.sh')::uuid) = 'বড় করিম', 'rename_share trims');
select pg_temp.fails($$select public.rename_share(current_setting('t.sh')::uuid, ' ')$$, 'INVALID_NAME', 'rename empty');
select public.remove_share(current_setting('t.sh')::uuid);
select pg_temp.ok((select count(*) from public.shares where id = current_setting('t.sh')::uuid) = 0, 'remove_share in setup');
select public.add_shares(current_setting('t.am')::uuid, 1);
select pg_temp.ok((select count(distinct label) = count(*) from public.shares where member_id = current_setting('t.am')::uuid), 'labels stay unique after removal');

-- ---------- code regeneration, update ----------
select pg_temp.ok(public.regenerate_join_code(current_setting('t.c')::uuid) ~ '^DRW-[A-Z0-9]{4}$' , 'regenerate format');
select pg_temp.fails($$select public.request_join(current_setting('t.code'))$$, 'INVALID_CODE', 'old code invalid');
select public.update_committee(current_setting('t.c')::uuid, ' নতুন নাম ', 'warn');
select pg_temp.ok((select name = 'নতুন নাম' and unpaid_rule = 'warn' from public.committees where id = current_setting('t.c')::uuid), 'update_committee');
select pg_temp.fails($$select public.update_committee(current_setting('t.c')::uuid, ' ', 'warn')$$, 'INVALID_NAME', 'update empty name');

-- ---------- reject, blocked, no direct writes ----------
select pg_temp.as_user(:d);
select pg_temp.ok((select count(*) from public.committees) = 0 and (select count(*) from public.committee_members) = 0 and (select count(*) from public.shares) = 0, 'outsider sees nothing');
select pg_temp.fails($$insert into public.shares(committee_id, member_id, label) values (current_setting('t.c')::uuid, current_setting('t.am')::uuid, 'x')$$, 'permission denied', 'no direct insert');
select pg_temp.fails($$select public.preview_join_code('')$$, 'INVALID_CODE', 'empty code');
select pg_temp.as_admin_db();
select set_config('t.code2', (select join_code from public.committees where id = current_setting('t.c')::uuid), false);
select pg_temp.as_user(:d);
select set_config('t.dreq', public.request_join(current_setting('t.code2'))::text, false);
select pg_temp.as_user(:a);
select public.respond_join_request(current_setting('t.dreq')::uuid, false, 0, null);
select pg_temp.ok((select status from public.committee_members where id = current_setting('t.dreq')::uuid) = 'rejected', 'rejected');
select pg_temp.as_user(:d);
select pg_temp.ok((select count(*) from public.committees) = 0, 'rejected sees no committee');
select pg_temp.as_admin_db();
update public.committees set is_blocked = true where id = current_setting('t.c')::uuid;
select pg_temp.as_user(:d);
select pg_temp.fails($$select public.request_join(current_setting('t.code2'))$$, 'COMMITTEE_BLOCKED', 'blocked committee join');
select pg_temp.as_user(:a);
select pg_temp.fails($$select public.add_shares(current_setting('t.am')::uuid, 1)$$, 'COMMITTEE_BLOCKED', 'blocked committee manager action');
select pg_temp.as_admin_db();
update public.committees set is_blocked = false where id = current_setting('t.c')::uuid;

-- ---------- running committee ----------
update public.committees set status = 'running' where id = current_setting('t.c')::uuid;
select pg_temp.as_user(:d);
select set_config('t.dreq', public.request_join(current_setting('t.code2'))::text, false);
select pg_temp.as_user(:a);
select pg_temp.fails($$select public.respond_join_request(current_setting('t.dreq')::uuid, true, 1, null)$$, 'COMMITTEE_RUNNING', 'running: approve with shares');
select pg_temp.fails($$select public.add_shares(current_setting('t.am')::uuid, 1)$$, 'COMMITTEE_RUNNING', 'running: add_shares');
select pg_temp.fails($$select public.remove_share((select id from public.shares where member_id = current_setting('t.am')::uuid limit 1))$$, 'COMMITTEE_NOT_SETUP', 'running: remove_share');
select pg_temp.fails($$select public.delete_committee(current_setting('t.c')::uuid)$$, 'COMMITTEE_NOT_SETUP', 'running: delete');
select public.respond_join_request(current_setting('t.dreq')::uuid, true, 0, null);
select pg_temp.ok((select status = 'approved' from public.committee_members where id = current_setting('t.dreq')::uuid), 'running: approve with 0 shares ok');

-- ---------- archive & delete ----------
select public.set_archived(current_setting('t.c')::uuid, true);
select pg_temp.ok((select archived_by_manager from public.committees where id = current_setting('t.c')::uuid), 'archived');
select public.set_archived(current_setting('t.c')::uuid, false);
select pg_temp.ok(not (select archived_by_manager from public.committees where id = current_setting('t.c')::uuid), 'unarchived');
select public.delete_committee(current_setting('t.c2')::uuid);
select pg_temp.ok((select count(*) from public.committees where id = current_setting('t.c2')::uuid) = 0, 'setup committee deleted');
select pg_temp.ok((select count(*) from public.committee_members where id = current_setting('t.off2')::uuid) = 0 and (select count(*) from public.shares where member_id = current_setting('t.off2')::uuid) = 0, 'delete cascades members and shares');
select pg_temp.as_admin_db();
select pg_temp.fails($$select public.create_committee('x', 1, 'monthly_day', 1, '2027-01-01', 'exclude')$$, 'NOT_AUTH', 'create needs auth');
rollback;
