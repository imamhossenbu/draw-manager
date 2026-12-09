\ir _helpers.sql
\set a '''00000000-0000-0000-0000-00000000000a'''
\set b '''00000000-0000-0000-0000-00000000000b'''
\set c '''00000000-0000-0000-0000-00000000000c'''
\set d '''00000000-0000-0000-0000-00000000000d'''
select pg_temp.new_user(:a, 'করিম', '01712345678');
select pg_temp.new_user(:b, 'রহিম', '01812990011');
select pg_temp.new_user(:c, 'সালমা', '01912345678');
select pg_temp.new_user(:d, 'বাইরের', '01612345678');

-- ---------- setup ----------
select pg_temp.as_user(:a);
select set_config('t.c', public.create_committee('মাসিক ৫০০০', 5000, 'monthly_day', 10, '2027-01-10', 'exclude')::text, false);
select set_config('t.code', (select join_code from public.committees where id = current_setting('t.c')::uuid), false);
select set_config('t.ma', (select id::text from public.committee_members where committee_id = current_setting('t.c')::uuid and user_id = :a), false);
select public.add_shares(current_setting('t.ma')::uuid, 1);
select pg_temp.as_user(:b);
select set_config('t.breq', public.request_join(current_setting('t.code'))::text, false);
select pg_temp.as_user(:a);
select public.respond_join_request(current_setting('t.breq')::uuid, true, 2, null);
-- other committee with its own share
select set_config('t.c2', public.create_committee('অন্য', 1000, 'monthly_day', 10, '2027-01-10', 'exclude')::text, false);
select public.add_shares((select id from public.committee_members where committee_id = current_setting('t.c2')::uuid and user_id = :a), 1);
select set_config('t.sx', (select id::text from public.shares where committee_id = current_setting('t.c2')::uuid limit 1), false);
select set_config('t.s1', (select id::text from public.shares where member_id = current_setting('t.ma')::uuid limit 1), false);
select set_config('t.s2', (select id::text from public.shares where committee_id = current_setting('t.c')::uuid and member_id <> current_setting('t.ma')::uuid order by id limit 1), false);
select set_config('t.s3', (select id::text from public.shares where committee_id = current_setting('t.c')::uuid and member_id <> current_setting('t.ma')::uuid order by id desc limit 1), false);

-- not running yet
select pg_temp.ok(public.start_committee(current_setting('t.c')::uuid) = 3, 'started');
select set_config('t.r1', (select id::text from public.rounds where committee_id = current_setting('t.c')::uuid and number = 1), false);
select set_config('t.r2', (select id::text from public.rounds where committee_id = current_setting('t.c')::uuid and number = 2), false);
select pg_temp.as_admin_db();

-- setup committee -> COMMITTEE_NOT_RUNNING (needs a round; fabricate as db owner)
select pg_temp.as_admin_db();
insert into public.rounds (committee_id, number, scheduled_date, pot) values (current_setting('t.c2')::uuid, 1, '2027-01-10', 1000);
select set_config('t.rx', (select id::text from public.rounds where committee_id = current_setting('t.c2')::uuid), false);
select pg_temp.as_user(:a);
select pg_temp.fails($$select public.record_payment(current_setting('t.rx')::uuid, current_setting('t.sx')::uuid, '2027-01-05', 'cash')$$, 'COMMITTEE_NOT_RUNNING', 'setup committee refuses payments');

-- ---------- record_payment ----------
select set_config('t.p1', public.record_payment(current_setting('t.r1')::uuid, current_setting('t.s1')::uuid, '2027-01-05', 'cash', 'TX1', 'secret note')::text, false);
select pg_temp.ok((select amount from public.payments where id = current_setting('t.p1')::uuid) = 5000, 'amount = installment');
select pg_temp.ok((select recorded_by from public.payments where id = current_setting('t.p1')::uuid) = :a, 'recorded_by');
select pg_temp.ok((select count(*) from public.payment_log where action = 'insert' and share_id = current_setting('t.s1')::uuid and amount = 5000 and actor_id = :a and paid_on = '2027-01-05' and method = 'cash') = 1, 'insert log row');
select pg_temp.fails($$select public.record_payment(current_setting('t.r1')::uuid, current_setting('t.s1')::uuid, '2027-01-05', 'cash')$$, 'ALREADY_PAID', 'duplicate');
select pg_temp.fails($$select public.record_payment(current_setting('t.r1')::uuid, current_setting('t.s2')::uuid, null, 'cash')$$, 'INVALID_DATE', 'null date');
select pg_temp.fails($$select public.record_payment(current_setting('t.r1')::uuid, current_setting('t.s2')::uuid, '2027-01-05', 'gold')$$, 'INVALID_METHOD', 'bad method');
select pg_temp.fails($$select public.record_payment(current_setting('t.r1')::uuid, current_setting('t.sx')::uuid, '2027-01-05', 'cash')$$, 'NOT_MEMBER', 'share from other committee');
select pg_temp.fails($$select public.record_payment(current_setting('t.rx')::uuid, current_setting('t.s2')::uuid, '2027-01-05', 'cash')$$, 'NOT_MEMBER', 'round from other committee');
-- advance payment
select pg_temp.ok(public.record_payment(current_setting('t.r2')::uuid, current_setting('t.s1')::uuid, '2027-01-06', 'bkash', 'T2') is not null, 'advance for round 2 while round 1 current');

-- non-manager / outsider
select pg_temp.as_user(:b);
select pg_temp.fails($$select public.record_payment(current_setting('t.r1')::uuid, current_setting('t.s2')::uuid, '2027-01-05', 'cash')$$, 'NOT_MANAGER', 'member cannot record');
select pg_temp.fails($$select public.record_payments_bulk(current_setting('t.r1')::uuid, array[current_setting('t.s2')::uuid], '2027-01-05', 'cash')$$, 'NOT_MANAGER', 'member cannot bulk');
select pg_temp.as_user(:a);

-- ---------- bulk ----------
select pg_temp.ok(public.record_payments_bulk(current_setting('t.r1')::uuid, array[current_setting('t.s1')::uuid, current_setting('t.s2')::uuid, current_setting('t.s3')::uuid], '2027-01-07', 'cash') = 2, 'bulk returns 2');
select pg_temp.ok((select count(*) from public.payments where round_id = current_setting('t.r1')::uuid) = 3, '3 payments in round 1');
select pg_temp.ok((select paid_on from public.payments where round_id = current_setting('t.r1')::uuid and share_id = current_setting('t.s1')::uuid) = '2027-01-05', 'bulk did not touch existing');
select pg_temp.fails($$select public.record_payments_bulk(current_setting('t.r2')::uuid, array[current_setting('t.s2')::uuid, current_setting('t.sx')::uuid], '2027-01-07', 'cash')$$, 'NOT_MEMBER', 'bulk with foreign share');
select pg_temp.ok((select count(*) from public.payments where round_id = current_setting('t.r2')::uuid) = 1, 'foreign bulk inserted nothing');
select pg_temp.fails($$select public.record_payments_bulk(current_setting('t.r2')::uuid, array[current_setting('t.s2')::uuid], null, 'cash')$$, 'INVALID_DATE', 'bulk null date');
select pg_temp.fails($$select public.record_payments_bulk(current_setting('t.r2')::uuid, array[current_setting('t.s2')::uuid], '2027-01-07', 'x')$$, 'INVALID_METHOD', 'bulk bad method');

-- ---------- update ----------
select pg_temp.fails($$select public.update_payment(current_setting('t.p1')::uuid, '2027-01-08', 'zzz', null, null)$$, 'INVALID_METHOD', 'update bad method');
select pg_temp.fails($$select public.update_payment(current_setting('t.p1')::uuid, null, 'cash', null, null)$$, 'INVALID_DATE', 'update null date');
select public.update_payment(current_setting('t.p1')::uuid, '2027-01-08', 'nagad', 'TX9', 'n');
select pg_temp.ok((select paid_on = '2027-01-08' and method = 'nagad' and txn_id = 'TX9' from public.payments where id = current_setting('t.p1')::uuid), 'updated');
select pg_temp.ok((select count(*) from public.payment_log where action = 'update' and old_paid_on = '2027-01-05' and paid_on = '2027-01-08' and method = 'nagad') = 1, 'update log has old and new date');

-- ---------- visibility ----------
select pg_temp.as_user(:b);
select pg_temp.ok((select count(*) from public.payments) = 2, 'member sees only own shares payments');
select pg_temp.ok((select bool_and(share_id in (current_setting('t.s2')::uuid, current_setting('t.s3')::uuid)) from public.payments), 'only own share rows');
select pg_temp.ok((select count(*) from public.payment_log where share_id = current_setting('t.s1')::uuid) >= 3, 'member reads log of others');
select pg_temp.fails($$select txn_id from public.payment_log$$, 'txn_id', 'log has no txn_id');
select pg_temp.fails($$select note from public.payment_log$$, 'note', 'log has no note');
select pg_temp.ok((select paid from public.round_payment_status(current_setting('t.r1')::uuid) where share_id = current_setting('t.s1')::uuid), 'status: s1 paid');
select pg_temp.ok((select not paid from public.round_payment_status(current_setting('t.r2')::uuid) where share_id = current_setting('t.s2')::uuid), 'status: s2 unpaid r2');
select pg_temp.ok((select count(*) from public.round_payment_status(current_setting('t.r1')::uuid)) = 3, 'status lists all 3 shares');
select pg_temp.fails($$select public.delete_payment(current_setting('t.p1')::uuid)$$, 'NOT_MANAGER', 'member cannot delete');
select pg_temp.as_user(:d);
select pg_temp.fails($$select * from public.round_payment_status(current_setting('t.r1')::uuid)$$, 'NOT_MEMBER', 'outsider status');
select pg_temp.ok((select count(*) from public.payments) = 0 and (select count(*) from public.payment_log) = 0, 'outsider sees nothing');

-- ---------- delete ----------
select pg_temp.as_user(:a);
select public.delete_payment(current_setting('t.p1')::uuid);
select pg_temp.ok((select count(*) from public.payments where id = current_setting('t.p1')::uuid) = 0, 'deleted');
select pg_temp.as_user(:b);
select pg_temp.ok((select count(*) from public.payment_log where action = 'delete' and share_id = current_setting('t.s1')::uuid and actor_id = :a) = 1, 'member sees delete log row');

-- ---------- drawn round ----------
select pg_temp.as_user(:a);
select set_config('t.p2', (select id::text from public.payments where round_id = current_setting('t.r1')::uuid and share_id = current_setting('t.s2')::uuid), false);
select pg_temp.as_admin_db();
update public.rounds set status = 'drawn' where id = current_setting('t.r1')::uuid;
select pg_temp.as_user(:a);
select pg_temp.fails($$select public.delete_payment(current_setting('t.p2')::uuid)$$, 'ROUND_DRAWN', 'drawn: delete locked');
select pg_temp.fails($$select public.update_payment(current_setting('t.p2')::uuid, '2027-01-09', 'cash', null, null)$$, 'ROUND_DRAWN', 'drawn: update locked');
select pg_temp.ok(public.record_payment(current_setting('t.r1')::uuid, current_setting('t.s1')::uuid, '2027-01-12', 'cash') is not null, 'drawn: late record allowed');

-- ---------- blocked ----------
select pg_temp.as_admin_db();
update public.committees set is_blocked = true where id = current_setting('t.c')::uuid;
select pg_temp.as_user(:a);
select pg_temp.fails($$select public.record_payment(current_setting('t.r2')::uuid, current_setting('t.s2')::uuid, '2027-01-12', 'cash')$$, 'COMMITTEE_BLOCKED', 'blocked');
rollback;
