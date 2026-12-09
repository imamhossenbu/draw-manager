\ir _helpers.sql
\set a '''00000000-0000-0000-0000-00000000000a'''
\set b '''00000000-0000-0000-0000-00000000000b'''
\set d '''00000000-0000-0000-0000-00000000000d'''
select pg_temp.new_user(:a, 'করিম', '01712345678');
select pg_temp.new_user(:b, 'রহিম', '01812990011');
select pg_temp.new_user(:d, 'বাইরের', '01612345678');

-- ---------- setup: 4 shares (a: s1,s2  b: s3,s4), exclude rule ----------
select pg_temp.as_user(:a);
select set_config('t.c', public.create_committee('মাসিক ৫০০০', 5000, 'monthly_day', 10, '2027-01-10', 'exclude')::text, false);
select set_config('t.ma', (select id::text from public.committee_members where committee_id = current_setting('t.c')::uuid and user_id = :a), false);
select public.add_shares(current_setting('t.ma')::uuid, 2);
select set_config('t.code', (select join_code from public.committees where id = current_setting('t.c')::uuid), false);
select pg_temp.as_user(:b);
select set_config('t.breq', public.request_join(current_setting('t.code'))::text, false);
select pg_temp.as_user(:a);
select public.respond_join_request(current_setting('t.breq')::uuid, true, 2, null);
select set_config('t.s1', (select id::text from public.shares where committee_id = current_setting('t.c')::uuid and label = 'করিম-১'), false);
select set_config('t.s2', (select id::text from public.shares where committee_id = current_setting('t.c')::uuid and label = 'করিম-২'), false);
select set_config('t.s3', (select id::text from public.shares where committee_id = current_setting('t.c')::uuid and label = 'রহিম-১'), false);
select set_config('t.s4', (select id::text from public.shares where committee_id = current_setting('t.c')::uuid and label = 'রহিম-২'), false);
select pg_temp.ok(public.start_committee(current_setting('t.c')::uuid) = 4, 'started with 4 rounds');
select set_config('t.r1', (select id::text from public.rounds where committee_id = current_setting('t.c')::uuid and number = 1), false);
select set_config('t.r2', (select id::text from public.rounds where committee_id = current_setting('t.c')::uuid and number = 2), false);
select set_config('t.r3', (select id::text from public.rounds where committee_id = current_setting('t.c')::uuid and number = 3), false);
select set_config('t.r4', (select id::text from public.rounds where committee_id = current_setting('t.c')::uuid and number = 4), false);
-- every round is due today (Dhaka)
select pg_temp.as_admin_db();
update public.rounds set scheduled_date = (now() at time zone 'Asia/Dhaka')::date where committee_id = current_setting('t.c')::uuid;

-- ---------- structural ----------
select pg_temp.ok(position('for update' in pg_get_functiondef('public.draw_round'::regproc)) > 0, 'draw locks the round');
select pg_temp.ok(position('random()' in pg_get_functiondef('public.draw_round'::regproc)) = 0, 'draw does not use random()');
select pg_temp.ok(position('for no key update' in pg_get_functiondef('public.draw_round'::regproc)) > 0
  and position('for no key update' in pg_get_functiondef('public.cancel_draw'::regproc)) > 0, 'committee lock is no key update (no FK deadlock)');

-- ---------- setup committee -> COMMITTEE_NOT_RUNNING ----------
select pg_temp.as_user(:a);
select set_config('t.c2', public.create_committee('অন্য', 1000, 'monthly_day', 10, '2027-01-10', 'exclude')::text, false);
select pg_temp.as_admin_db();
insert into public.rounds (committee_id, number, scheduled_date, pot) values (current_setting('t.c2')::uuid, 1, '2026-01-01', 1000);
select set_config('t.rx', (select id::text from public.rounds where committee_id = current_setting('t.c2')::uuid), false);
select pg_temp.as_user(:a);
select pg_temp.fails($$select public.draw_round(current_setting('t.rx')::uuid)$$, 'COMMITTEE_NOT_RUNNING', 'setup committee cannot draw');

-- ---------- access ----------
select pg_temp.as_user(:b);
select pg_temp.fails($$select public.draw_round(current_setting('t.r1')::uuid)$$, 'NOT_MANAGER', 'member cannot draw');
select pg_temp.as_user(:d);
select pg_temp.fails($$select public.draw_round(current_setting('t.r1')::uuid)$$, 'NOT_MANAGER', 'outsider cannot draw');
select pg_temp.fails($$select * from public.draw_preview(current_setting('t.r1')::uuid)$$, 'NOT_MEMBER', 'outsider preview');

-- ---------- order / date / eligibility ----------
select pg_temp.as_user(:a);
select pg_temp.fails($$select public.draw_round(current_setting('t.r2')::uuid)$$, 'ROUND_NOT_NEXT', 'round 2 before round 1');
select pg_temp.as_admin_db();
update public.rounds set scheduled_date = (now() at time zone 'Asia/Dhaka')::date + 1 where id = current_setting('t.r1')::uuid;
select pg_temp.as_user(:a);
select pg_temp.fails($$select public.draw_round(current_setting('t.r1')::uuid)$$, 'TOO_EARLY', 'future round');
select pg_temp.as_admin_db();
update public.rounds set scheduled_date = (now() at time zone 'Asia/Dhaka')::date where id = current_setting('t.r1')::uuid;
select pg_temp.as_user(:a);
select pg_temp.fails($$select public.draw_round(current_setting('t.r1')::uuid)$$, 'NO_ELIGIBLE', 'nobody paid (exclude)');

select public.record_payments_bulk(current_setting('t.r1')::uuid, array[current_setting('t.s1')::uuid, current_setting('t.s2')::uuid], '2027-01-05', 'cash');

-- preview as plain member
select pg_temp.as_user(:b);
select pg_temp.ok((select count(*) from public.draw_preview(current_setting('t.r1')::uuid)) = 4, 'preview: 4 rows');
select pg_temp.ok((select array_agg(label order by label) from public.draw_preview(current_setting('t.r1')::uuid)) = array['করিম-১','করিম-২','রহিম-১','রহিম-২'], 'preview ordered by label');
select pg_temp.ok((select bool_and(eligible and not unpaid) from public.draw_preview(current_setting('t.r1')::uuid) where share_id in (current_setting('t.s1')::uuid, current_setting('t.s2')::uuid)), 'preview: payers eligible');
select pg_temp.ok((select bool_and(not eligible and unpaid) from public.draw_preview(current_setting('t.r1')::uuid) where share_id in (current_setting('t.s3')::uuid, current_setting('t.s4')::uuid)), 'preview: non-payers excluded and unpaid');

-- ---------- draw round 1 ----------
select pg_temp.as_user(:a);
select set_config('t.w1', public.draw_round(current_setting('t.r1')::uuid)::text, false);
select pg_temp.ok(current_setting('t.w1')::uuid in (current_setting('t.s1')::uuid, current_setting('t.s2')::uuid), 'winner in {s1,s2}');
select pg_temp.ok((select status = 'drawn' and winner_share_id = current_setting('t.w1')::uuid from public.rounds where id = current_setting('t.r1')::uuid), 'round drawn with winner');
select pg_temp.ok((select cardinality(eligible_share_ids) = 2 and eligible_share_ids @> array[current_setting('t.s1')::uuid, current_setting('t.s2')::uuid] from public.rounds where id = current_setting('t.r1')::uuid), 'eligible = {s1,s2}');
select pg_temp.ok((select winner_member_id = current_setting('t.ma')::uuid from public.rounds where id = current_setting('t.r1')::uuid), 'winner_member_id set');
select pg_temp.ok((select drawn_by = :a and drawn_at is not null from public.rounds where id = current_setting('t.r1')::uuid), 'drawn_by / drawn_at');
select pg_temp.ok((select status = 'running' from public.committees where id = current_setting('t.c')::uuid), 'still running');
select pg_temp.fails($$select public.draw_round(current_setting('t.r1')::uuid)$$, 'ROUND_DRAWN', 'draw twice');

-- ---------- mark_payout ----------
select pg_temp.fails($$select public.mark_payout(current_setting('t.r2')::uuid, 'cash', '2027-01-11')$$, 'NOT_DRAWN', 'payout on upcoming round');
select pg_temp.fails($$select public.mark_payout(current_setting('t.r1')::uuid, 'gold', '2027-01-11')$$, 'INVALID_METHOD', 'payout bad method');
select pg_temp.fails($$select public.mark_payout(current_setting('t.r1')::uuid, 'cash', null)$$, 'INVALID_DATE', 'payout null date');
select pg_temp.as_user(:b);
select pg_temp.fails($$select public.mark_payout(current_setting('t.r1')::uuid, 'cash', '2027-01-11')$$, 'NOT_MANAGER', 'member cannot mark payout');
select pg_temp.as_user(:a);
select public.mark_payout(current_setting('t.r1')::uuid, 'bkash', '2027-01-11');
select pg_temp.ok((select payout_given_at = '2027-01-11' and payout_method = 'bkash' from public.rounds where id = current_setting('t.r1')::uuid), 'payout marked');

-- ---------- cancel ----------
select pg_temp.fails($$select public.cancel_draw(current_setting('t.r1')::uuid, '')$$, 'REASON_REQUIRED', 'empty reason');
select pg_temp.fails($$select public.cancel_draw(current_setting('t.r1')::uuid, '   ')$$, 'REASON_REQUIRED', 'blank reason');
select pg_temp.fails($$select public.cancel_draw(current_setting('t.r1')::uuid, null)$$, 'REASON_REQUIRED', 'null reason');
select pg_temp.fails($$select public.cancel_draw(current_setting('t.r2')::uuid, 'ভুল')$$, 'NOT_LATEST_DRAW', 'cancel upcoming round');
select pg_temp.as_user(:b);
select pg_temp.fails($$select public.cancel_draw(current_setting('t.r1')::uuid, 'ভুল')$$, 'NOT_MANAGER', 'member cannot cancel');
select pg_temp.as_user(:a);
select public.cancel_draw(current_setting('t.r1')::uuid, ' ভুল ');
select pg_temp.ok((select status = 'upcoming' and cancel_count = 1 and winner_share_id is null and winner_member_id is null
  and eligible_share_ids is null and drawn_at is null and drawn_by is null and payout_given_at is null and payout_method is null
  from public.rounds where id = current_setting('t.r1')::uuid), 'round reset after cancel');
select pg_temp.ok((select count(*) from public.cancelled_draws where round_id = current_setting('t.r1')::uuid
  and winner_share_id = current_setting('t.w1')::uuid and winner_member_id = current_setting('t.ma')::uuid
  and reason = 'ভুল' and cancelled_by = :a and drawn_at is not null and cancelled_at is not null
  and committee_id = current_setting('t.c')::uuid and cardinality(eligible_share_ids) = 2) = 1, 'cancelled_draws row');
select pg_temp.as_user(:b);
select pg_temp.ok((select count(*) from public.cancelled_draws where round_id = current_setting('t.r1')::uuid) = 1, 'member sees cancelled draw');
select pg_temp.fails($$insert into public.cancelled_draws (round_id, committee_id, reason) values (current_setting('t.r1')::uuid, current_setting('t.c')::uuid, 'x')$$, 'row-level security', 'member cannot insert cancelled_draws');
select pg_temp.as_user(:d);
select pg_temp.ok((select count(*) from public.cancelled_draws) = 0, 'outsider sees no cancelled draws');

-- redraw, then a second cancel is refused
select pg_temp.as_user(:a);
-- pool may not shrink after a cancel
select set_config('t.p2', (select id::text from public.payments where round_id = current_setting('t.r1')::uuid and share_id = current_setting('t.s2')::uuid), false);
select public.delete_payment(current_setting('t.p2')::uuid);
select pg_temp.fails($$select public.draw_round(current_setting('t.r1')::uuid)$$, 'POOL_SHRUNK', 'redraw with smaller pool');
select pg_temp.ok((select status = 'upcoming' from public.rounds where id = current_setting('t.r1')::uuid), 'round still upcoming after POOL_SHRUNK');
select public.record_payment(current_setting('t.r1')::uuid, current_setting('t.s2')::uuid, '2027-01-05', 'cash');
select set_config('t.w1', public.draw_round(current_setting('t.r1')::uuid)::text, false);
select pg_temp.ok(current_setting('t.w1')::uuid in (current_setting('t.s1')::uuid, current_setting('t.s2')::uuid), 'redraw winner in {s1,s2}');
select pg_temp.ok((select cardinality(eligible_share_ids) = 2 and eligible_share_ids @> array[current_setting('t.s1')::uuid, current_setting('t.s2')::uuid] from public.rounds where id = current_setting('t.r1')::uuid), 'redraw eligible = {s1,s2} (cancelled winner eligible again)');
select pg_temp.fails($$select public.cancel_draw(current_setting('t.r1')::uuid, 'আবার')$$, 'ALREADY_CANCELLED', 'second cancel');

-- ---------- round 2: earlier winner is excluded ----------
select public.record_payments_bulk(current_setting('t.r2')::uuid, array[current_setting('t.s1')::uuid, current_setting('t.s2')::uuid, current_setting('t.s3')::uuid, current_setting('t.s4')::uuid], '2027-02-05', 'cash');
select pg_temp.ok((select count(*) from public.draw_preview(current_setting('t.r2')::uuid)) = 3
  and not exists (select 1 from public.draw_preview(current_setting('t.r2')::uuid) where share_id = current_setting('t.w1')::uuid), 'preview drops earlier winner');
select set_config('t.w2', public.draw_round(current_setting('t.r2')::uuid)::text, false);
select pg_temp.ok(current_setting('t.w2')::uuid <> current_setting('t.w1')::uuid, 'round 2 winner differs');
select pg_temp.ok((select cardinality(eligible_share_ids) = 3 and not (current_setting('t.w1')::uuid = any(eligible_share_ids))
  and current_setting('t.w2')::uuid = any(eligible_share_ids) from public.rounds where id = current_setting('t.r2')::uuid), 'earlier winner not eligible; winner in eligible');
select pg_temp.fails($$select public.cancel_draw(current_setting('t.r1')::uuid, 'ভুল')$$, 'NOT_LATEST_DRAW', 'cancel non-latest');
select pg_temp.as_admin_db();
update public.rounds set drawn_at = now() - interval '25 hours' where id = current_setting('t.r2')::uuid;
select pg_temp.as_user(:a);
select pg_temp.fails($$select public.cancel_draw(current_setting('t.r2')::uuid, 'দেরি')$$, 'CANCEL_WINDOW_PASSED', 'cancel after 24h');

-- ---------- round 3: exactly one eligible share must win ----------
select set_config('t.only', (select id::text from public.shares where committee_id = current_setting('t.c')::uuid
  and id not in (current_setting('t.w1')::uuid, current_setting('t.w2')::uuid) order by id limit 1), false);
select public.record_payment(current_setting('t.r3')::uuid, current_setting('t.only')::uuid, '2027-03-05', 'cash');
select pg_temp.ok(public.draw_round(current_setting('t.r3')::uuid) = current_setting('t.only')::uuid, 'single eligible share wins');

-- ---------- round 4 (last): finishes, cancel re-opens ----------
select set_config('t.last', (select id::text from public.shares where committee_id = current_setting('t.c')::uuid
  and id not in (current_setting('t.w1')::uuid, current_setting('t.w2')::uuid, current_setting('t.only')::uuid)), false);
select public.record_payment(current_setting('t.r4')::uuid, current_setting('t.last')::uuid, '2027-04-05', 'cash');
select pg_temp.ok(public.draw_round(current_setting('t.r4')::uuid) = current_setting('t.last')::uuid, 'last share wins last round');
select pg_temp.ok((select status = 'finished' from public.committees where id = current_setting('t.c')::uuid), 'committee finished');
select public.cancel_draw(current_setting('t.r4')::uuid, 'ভুল নাম');
select pg_temp.ok((select status = 'running' from public.committees where id = current_setting('t.c')::uuid), 'cancel reopens committee');
select pg_temp.ok((select status = 'upcoming' from public.rounds where id = current_setting('t.r4')::uuid), 'last round upcoming again');

-- ---------- warn rule: unpaid still eligible ----------
select set_config('t.cw', public.create_committee('সতর্ক', 1000, 'monthly_day', 10, '2027-01-10', 'warn')::text, false);
select public.add_shares((select id from public.committee_members where committee_id = current_setting('t.cw')::uuid and user_id = :a), 1);
select public.add_offline_member(current_setting('t.cw')::uuid, 'জামাল', null, 2);
select pg_temp.ok(public.start_committee(current_setting('t.cw')::uuid) = 3, 'warn committee started');
select pg_temp.as_admin_db();
update public.rounds set scheduled_date = (now() at time zone 'Asia/Dhaka')::date where committee_id = current_setting('t.cw')::uuid;
select pg_temp.as_user(:a);
select set_config('t.wr1', (select id::text from public.rounds where committee_id = current_setting('t.cw')::uuid and number = 1), false);
select set_config('t.wr2', (select id::text from public.rounds where committee_id = current_setting('t.cw')::uuid and number = 2), false);
select pg_temp.ok((select bool_and(eligible and unpaid) and count(*) = 3 from public.draw_preview(current_setting('t.wr1')::uuid)), 'warn preview: all eligible, flagged unpaid');
select set_config('t.ww1', public.draw_round(current_setting('t.wr1')::uuid)::text, false);
select pg_temp.ok((select cardinality(eligible_share_ids) = 3 and winner_share_id = any(eligible_share_ids) from public.rounds where id = current_setting('t.wr1')::uuid), 'warn: unpaid draw, eligible = all 3');
select public.draw_round(current_setting('t.wr2')::uuid);
select pg_temp.ok((select cardinality(eligible_share_ids) = 2 and not (current_setting('t.ww1')::uuid = any(eligible_share_ids)) from public.rounds where id = current_setting('t.wr2')::uuid), 'warn: eligible = not-yet-won');

-- ---------- blocked ----------
select pg_temp.as_admin_db();
update public.committees set is_blocked = true where id = current_setting('t.c')::uuid;
select pg_temp.as_user(:a);
select pg_temp.fails($$select public.draw_round(current_setting('t.r4')::uuid)$$, 'COMMITTEE_BLOCKED', 'blocked committee cannot draw');
select pg_temp.fails($$select public.cancel_draw(current_setting('t.r3')::uuid, 'x')$$, 'COMMITTEE_BLOCKED', 'blocked committee cannot cancel');
rollback;
