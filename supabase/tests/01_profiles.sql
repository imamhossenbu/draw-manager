\ir _helpers.sql
select pg_temp.ok(public.normalize_phone('01712345678') = '+8801712345678', 'local');
select pg_temp.ok(public.normalize_phone('+880 1712-345678') = '+8801712345678', 'spaces/dash');
select pg_temp.ok(public.normalize_phone('৮৮০১৭১২৩৪৫৬৭৮') = '+8801712345678', 'bangla digits');
select pg_temp.fails($$select public.normalize_phone('0171234')$$, 'INVALID_PHONE', 'too short');
select pg_temp.fails($$select public.normalize_phone('01212345678')$$, 'INVALID_PHONE', 'bad operator digit');
select pg_temp.new_user('00000000-0000-0000-0000-00000000000a', 'করিম', '01712345678');
select pg_temp.ok((select phone from public.profiles where id = '00000000-0000-0000-0000-00000000000a') = '+8801712345678', 'profile auto-created with normalized phone');
-- new_user derives the auth email from the phone, which would collide first; use a distinct email here
select pg_temp.fails($$insert into auth.users (id, instance_id, aud, role, email, raw_user_meta_data, created_at, updated_at)
  values ('00000000-0000-0000-0000-00000000000b', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
          'dup@example.com', '{"full_name":"নকল","phone":"+880 1712 345678"}'::jsonb, now(), now())$$, 'PHONE_TAKEN', 'same number other format');

select pg_temp.new_user('00000000-0000-0000-0000-00000000000c', 'রহিম', '01812345678');
select pg_temp.fails($$select pg_temp.new_user('00000000-0000-0000-0000-00000000000d', 'x', 'abc')$$, 'INVALID_PHONE', 'signup with invalid phone fails');

-- update_my_profile
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select public.update_my_profile('  করিম উদ্দিন  ', 'https://x.supabase.co/storage/v1/object/public/avatars/00000000-0000-0000-0000-00000000000a/1.jpg');
select pg_temp.fails($$select public.update_my_profile('   ', null)$$, 'INVALID_NAME', 'empty name rejected');
-- RLS: own row only
select pg_temp.ok((select count(*) from public.profiles) = 1, 'sees only own profile row');
select pg_temp.ok((select count(*) from public.profiles where id = '00000000-0000-0000-0000-00000000000c') = 0, 'cannot select other profile');
select pg_temp.ok((select full_name from public.profiles) = 'করিম উদ্দিন', 'name trimmed and updated');
select pg_temp.as_admin_db();
select pg_temp.fails($$select public.update_my_profile('x', null)$$, 'NOT_AUTH', 'update_my_profile needs auth');
rollback;
