\ir _helpers.sql
select pg_temp.ok(1 = 1, 'harness');
rollback;
