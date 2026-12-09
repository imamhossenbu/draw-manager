-- Shared test helpers. Every test file starts with:  \ir _helpers.sql  and ends with:  rollback;
\set ON_ERROR_STOP 1
begin;

create function pg_temp.as_user(p uuid) returns void language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
end $$;
create function pg_temp.as_admin_db() returns void language plpgsql as $$
begin execute 'reset role'; perform set_config('request.jwt.claims', '', true); end $$;
create function pg_temp.ok(cond boolean, label text) returns void language plpgsql as $$
begin
  if cond is distinct from true then raise exception 'FAIL: %', label; end if;
  raise notice 'ok  %', label;
end $$;
-- expect an error whose hint or message matches
create function pg_temp.fails(sql text, expect text, label text) returns void language plpgsql as $$
declare h text; m text;
begin
  begin
    execute sql;
  exception when others then
    get stacked diagnostics h = pg_exception_hint, m = message_text;
    if coalesce(h, '') ilike '%' || expect || '%' or m ilike '%' || expect || '%' then
      raise notice 'ok  % (blocked: %)', label, coalesce(nullif(h, ''), m);
      return;
    end if;
    raise exception 'FAIL: % - wrong error: % / %', label, h, m;
  end;
  raise exception 'FAIL: % - expected an error', label;
end $$;
-- Creates an auth.users row (the profile trigger fires). Call as the db owner;
-- it resets the role itself, so the caller's role is reset afterwards.
create function pg_temp.new_user(p_id uuid, p_name text, p_phone text) returns uuid language plpgsql as $$
declare d text;
begin
  execute 'reset role';
  d := regexp_replace(translate(p_phone, '০১২৩৪৫৬৭৮৯', '0123456789'), '[^0-9]', '', 'g');
  if d like '0%' then d := '88' || d; end if;
  insert into auth.users (id, instance_id, aud, role, email, raw_user_meta_data, created_at, updated_at)
  values (p_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
          d || '@phone.drawmanager.app', json_build_object('full_name', p_name, 'phone', p_phone)::jsonb, now(), now());
  return p_id;
end $$;
grant execute on all functions in schema pg_temp to authenticated;
