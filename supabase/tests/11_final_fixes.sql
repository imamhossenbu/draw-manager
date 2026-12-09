\ir _helpers.sql
\set a '''00000000-0000-0000-0000-00000000000a'''
\set b '''00000000-0000-0000-0000-00000000000b'''
\set d '''00000000-0000-0000-0000-00000000000d'''
\set e '''00000000-0000-0000-0000-00000000000e'''
select pg_temp.new_user(:a, 'করিম', '01712345678');
select pg_temp.new_user(:b, 'রহিম', '01812990011');
select pg_temp.new_user(:d, 'বাইরের', '01612345678');
select pg_temp.new_user(:e, 'এ', '01512345671');
create function pg_temp.n(p_user uuid, p_kind text) returns bigint language sql as $$
  select count(*) from public.notifications where user_id = p_user and kind = p_kind $$;

-- ---------- setup: c (a manages; b 1 share; e 0 shares; offline with phone of d) ----------
select pg_temp.as_user(:a);
select set_config('t.c', public.create_committee('মাসিক', 5000, 'monthly_day', 10, '2027-01-10', 'exclude')::text, false);
select set_config('t.code', (select join_code from public.committees where id = current_setting('t.c')::uuid), false);
select set_config('t.ma', (select id::text from public.committee_members where committee_id = current_setting('t.c')::uuid and user_id = :a), false);
select public.add_shares(current_setting('t.ma')::uuid, 1);
select set_config('t.off', public.add_offline_member(current_setting('t.c')::uuid, 'অফলাইন', '01612345678', 1)::text, false);
select set_config('t.off0', public.add_offline_member(current_setting('t.c')::uuid, 'শেয়ারহীন', null, 0)::text, false);
select pg_temp.as_user(:b); select set_config('t.rb', public.request_join(current_setting('t.code'))::text, false);
select pg_temp.as_user(:e); select set_config('t.re', public.request_join(current_setting('t.code'))::text, false);
select pg_temp.as_user(:d); select set_config('t.rd', public.request_join(current_setting('t.code'))::text, false);
select pg_temp.as_user(:a);
select public.respond_join_request(current_setting('t.rb')::uuid, true, 1, null);
select public.respond_join_request(current_setting('t.re')::uuid, true, 0, null);
-- M1: offline link approval notifies the user (once)
select public.respond_join_request(current_setting('t.rd')::uuid, true, 0, current_setting('t.off')::uuid);
select pg_temp.as_admin_db();
select pg_temp.ok(pg_temp.n(:d, 'join_approved') = 1, 'M1: offline-link approval notifies join_approved');
select pg_temp.ok(pg_temp.n(:b, 'join_approved') = 1, 'M1: normal approval still notifies once');
select set_config('t.mb', (select id::text from public.committee_members where committee_id = current_setting('t.c')::uuid and user_id = :b), false);
select set_config('t.me', (select id::text from public.committee_members where committee_id = current_setting('t.c')::uuid and user_id = :e), false);

-- ---------- M7 / M5 on a setup committee ----------
select pg_temp.as_user(:a);
select set_config('t.c2', public.create_committee('দ্বিতীয়', 1000, 'monthly_day', 10, '2027-01-10', 'exclude')::text, false);
select set_config('t.code2', (select join_code from public.committees where id = current_setting('t.c2')::uuid), false);
select public.update_committee(current_setting('t.c2')::uuid, 'দ্বিতীয়', 'warn');
select pg_temp.ok((select unpaid_rule = 'warn' from public.committees where id = current_setting('t.c2')::uuid), 'M7: setup committee may change unpaid_rule');
-- remove_member in setup: member with shares + transfer rows
select pg_temp.as_admin_db();
insert into public.committee_members (committee_id, user_id, display_name, role, status)
  values (current_setting('t.c2')::uuid, :b, 'রহিম', 'member', 'approved');
select set_config('t.m2b', (select id::text from public.committee_members where committee_id = current_setting('t.c2')::uuid and user_id = :b), false);
select set_config('t.m2a', (select id::text from public.committee_members where committee_id = current_setting('t.c2')::uuid and user_id = :a), false);
insert into public.shares (committee_id, member_id, label) values (current_setting('t.c2')::uuid, current_setting('t.m2b')::uuid, 'x2b');
insert into public.share_transfers (committee_id, share_id, from_member, to_member)
  select current_setting('t.c2')::uuid, id, current_setting('t.m2a')::uuid, current_setting('t.m2b')::uuid from public.shares where label = 'x2b';
select pg_temp.as_user(:b);
select pg_temp.fails($$select public.remove_member(current_setting('t.m2b')::uuid)$$, 'NOT_MANAGER', 'remove_member: non-manager refused');
select pg_temp.as_user(:a);
select pg_temp.fails($$select public.remove_member(gen_random_uuid())$$, 'NOT_MEMBER', 'remove_member: unknown member');
select pg_temp.fails($$select public.remove_member(current_setting('t.m2a')::uuid)$$, 'SOLE_MANAGER', 'remove_member: manager cannot remove self');
select public.remove_member(current_setting('t.m2b')::uuid);
select pg_temp.ok(not exists (select 1 from public.committee_members where id = current_setting('t.m2b')::uuid)
  and not exists (select 1 from public.shares where label = 'x2b')
  and not exists (select 1 from public.share_transfers where to_member = current_setting('t.m2b')::uuid), 'remove_member: setup deletes member, shares and transfers');
-- M5: finished or manager-less committee cannot be joined
select pg_temp.as_admin_db();
update public.committees set status = 'finished' where id = current_setting('t.c2')::uuid;
select pg_temp.as_user(:d);
select pg_temp.fails($$select public.request_join(current_setting('t.code2'))$$, 'INVALID_CODE', 'M5: request_join finished');
select pg_temp.fails($$select * from public.preview_join_code(current_setting('t.code2'))$$, 'INVALID_CODE', 'M5: preview finished');
select pg_temp.as_admin_db();
update public.committees set status = 'setup', manager_id = null where id = current_setting('t.c2')::uuid;
select pg_temp.as_user(:d);
select pg_temp.fails($$select public.request_join(current_setting('t.code2'))$$, 'INVALID_CODE', 'M5: request_join no manager');
select pg_temp.fails($$select * from public.preview_join_code(current_setting('t.code2'))$$, 'INVALID_CODE', 'M5: preview no manager');
select pg_temp.ok((select count(*) = 1 from public.preview_join_code(current_setting('t.code'))), 'M5: normal preview still works');

-- ---------- start c ----------
select pg_temp.as_user(:a);
select public.start_committee(current_setting('t.c')::uuid);
select set_config('t.r1', (select id::text from public.rounds where committee_id = current_setting('t.c')::uuid and number = 1), false);
select set_config('t.sb', (select id::text from public.shares where member_id = current_setting('t.mb')::uuid limit 1), false);
select set_config('t.s1', (select id::text from public.shares where member_id = current_setting('t.ma')::uuid limit 1), false);
select pg_temp.fails($$select public.update_committee(current_setting('t.c')::uuid, 'নাম', 'warn')$$, 'COMMITTEE_RUNNING', 'M7: running committee refuses unpaid_rule change');
select public.update_committee(current_setting('t.c')::uuid, 'নতুন নাম', 'exclude');
select pg_temp.ok((select name = 'নতুন নাম' and unpaid_rule = 'exclude' from public.committees where id = current_setting('t.c')::uuid), 'M7: running committee may rename / same rule');

-- remove_member in a running committee
select pg_temp.fails($$select public.remove_member(current_setting('t.mb')::uuid)$$, 'MEMBER_HAS_SHARES', 'remove_member: running, owns shares');
select public.remove_member(current_setting('t.me')::uuid);
select pg_temp.ok((select status = 'removed' from public.committee_members where id = current_setting('t.me')::uuid), 'remove_member: running, no shares -> removed');
select pg_temp.as_user(:e);
select pg_temp.ok(not public.is_committee_member(current_setting('t.c')::uuid), 'remove_member: removed user loses member access');
select pg_temp.as_user(:a);
select public.remove_member(current_setting('t.off0')::uuid);
select pg_temp.ok((select status = 'removed' from public.committee_members where id = current_setting('t.off0')::uuid), 'remove_member: offline member without shares removed');

-- ---------- M11: draw_cancelled carries the label ----------
select pg_temp.as_admin_db();
update public.rounds set status = 'drawn', winner_share_id = current_setting('t.s1')::uuid, winner_member_id = current_setting('t.ma')::uuid,
  drawn_at = now(), eligible_share_ids = array[current_setting('t.s1')::uuid] where id = current_setting('t.r1')::uuid;
select pg_temp.as_user(:a);
select public.cancel_draw(current_setting('t.r1')::uuid, 'ভুল');
select pg_temp.as_admin_db();
select pg_temp.ok((select data->>'label' = (select label from public.shares where id = current_setting('t.s1')::uuid)
  from public.notifications where kind = 'draw_cancelled' and user_id = :b), 'M11: draw_cancelled data has the winner label');

-- ---------- I-4: purge does not write a fake payment_log update ----------
select pg_temp.as_user(:a);
select set_config('t.p', public.record_payment(current_setting('t.r1')::uuid, current_setting('t.sb')::uuid, '2027-01-05', 'cash')::text, false);
select pg_temp.as_admin_db();
update public.payments set recorded_by = :b where id = current_setting('t.p')::uuid;
select set_config('t.log_n', (select count(*)::text from public.payment_log where share_id = current_setting('t.sb')::uuid), false);
select set_config('t.upd', (select updated_at::text from public.payments where id = current_setting('t.p')::uuid), false);
select pg_temp.ok(current_setting('t.log_n')::int = 1, 'I-4: one log row (insert) before purge');
insert into public.deletion_requests (user_id, purge_after) values (:b, now() - interval '1 day');
select pg_temp.ok(public.purge_due_accounts() = 1, 'I-4: b purged');
select pg_temp.ok((select count(*) from public.payment_log where share_id = current_setting('t.sb')::uuid)::text = current_setting('t.log_n'), 'I-4: payment_log unchanged by purge');
select pg_temp.ok((select recorded_by is null and amount = 5000 and updated_at::text = current_setting('t.upd') from public.payments where id = current_setting('t.p')::uuid), 'I-4: payment intact, recorded_by null, updated_at unchanged');
select pg_temp.as_user(:a);
select public.update_payment(current_setting('t.p')::uuid, '2027-01-06', 'bkash', null, null);
select pg_temp.ok((select count(*) from public.payment_log where share_id = current_setting('t.sb')::uuid and action = 'update') = 1, 'I-4: real update is still logged');

rollback;
