\ir _helpers.sql
\set a '''00000000-0000-0000-0000-00000000000a'''
select pg_temp.new_user(:a, 'করিম', '01712345678');

-- authenticated / anon cannot touch the throttle
select pg_temp.as_user(:a);
select pg_temp.fails($$select public._signup_allowed('1.2.3.4')$$, 'permission denied', 'authenticated cannot call _signup_allowed');
select pg_temp.fails($$select count(*) from public.signup_attempts$$, 'permission denied', 'authenticated cannot read signup_attempts');
reset role;
set local role anon;
select pg_temp.fails($$select public._signup_allowed('1.2.3.4')$$, 'permission denied', 'anon cannot call _signup_allowed');
reset role;

-- service_role: 5 per IP per hour, other IPs unaffected
set local role service_role;
select pg_temp.ok(public._signup_allowed('9.9.9.1'), 'signup 1 allowed');
select pg_temp.ok(public._signup_allowed('9.9.9.1'), 'signup 2 allowed');
select pg_temp.ok(public._signup_allowed('9.9.9.1'), 'signup 3 allowed');
select pg_temp.ok(public._signup_allowed('9.9.9.1'), 'signup 4 allowed');
select pg_temp.ok(public._signup_allowed('9.9.9.1'), 'signup 5 allowed');
select pg_temp.ok(not public._signup_allowed('9.9.9.1'), '6th signup from same IP refused');
select pg_temp.ok(public._signup_allowed('9.9.9.2'), 'other IP still allowed');
select pg_temp.ok(public._signup_allowed(null), 'null IP counted as unknown');

-- attempts older than an hour do not count
reset role;
update public.signup_attempts set created_at = now() - interval '2 hours' where ip = '9.9.9.1';
set local role service_role;
select pg_temp.ok(public._signup_allowed('9.9.9.1'), 'allowed again after an hour');

-- global cap 200/hour
insert into public.signup_attempts (ip) select 'bulk-' || g from generate_series(1, 200) g;
select pg_temp.ok(not public._signup_allowed('9.9.9.3'), 'global hourly cap refuses new IP');
reset role;

rollback;
