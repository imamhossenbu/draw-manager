\ir _helpers.sql
\set a '''00000000-0000-0000-0000-00000000000a'''
\set b '''00000000-0000-0000-0000-00000000000b'''
select pg_temp.new_user(:a, 'করিম', '01712345678');
select pg_temp.new_user(:b, 'রহিম', '01812345678');

select pg_temp.ok((select public and file_size_limit = 2097152 from storage.buckets where id = 'avatars'), 'avatars bucket is public, 2 MB');

-- The project origin comes from vault push_url, else app_config.public_base_url, else any
-- *.supabase.co host. Read it as the db owner so the tests pass in every environment.
select public._project_origin() is not null as has_origin,
       coalesce(public._project_origin(), 'https://x.supabase.co') || '/storage/v1/object/public/avatars/' as base \gset
\set own :base '00000000-0000-0000-0000-00000000000a/'
\set other :base '00000000-0000-0000-0000-00000000000b/'

select pg_temp.ok(not has_function_privilege('authenticated', 'public._project_origin()', 'execute'), '_project_origin is not callable by users');

-- update_my_profile: the object must exist in the caller's own folder of this project
select pg_temp.as_user(:a);
select pg_temp.fails(format('select public.update_my_profile(%L, %L)', 'করিম', :'own' || '1765000000000.jpg'),
  'INVALID_AVATAR', 'URL to a missing object rejected');
insert into storage.objects (bucket_id, name, owner) values ('avatars', '00000000-0000-0000-0000-00000000000a/1765000000000.jpg', auth.uid());
select public.update_my_profile('করিম', :'own' || '1765000000000.jpg');
select pg_temp.ok((select avatar_url from public.profiles) = (:'own' || '1765000000000.jpg'), 'own avatar URL saved');
select public.update_my_profile('করিম নতুন', (select avatar_url from public.profiles));
select pg_temp.ok((select full_name from public.profiles) = 'করিম নতুন', 'name-only save keeps the current URL');
select pg_temp.fails($$select public.update_my_profile('করিম', 'https://evil.example/a.png')$$, 'INVALID_AVATAR', 'foreign URL rejected');
select pg_temp.fails(format('select public.update_my_profile(%L, %L)', 'করিম', :'other' || '1.jpg'),
  'INVALID_AVATAR', 'another user''s folder rejected');
select pg_temp.fails(format('select public.update_my_profile(%L, %L)', 'করিম', :'own' || '../x.jpg'),
  'INVALID_AVATAR', 'path traversal rejected');
select pg_temp.fails($$select public.update_my_profile('', null)$$, 'INVALID_NAME', 'empty name rejected');
\if :has_origin
select pg_temp.fails(format('select public.update_my_profile(%L, %L)', 'করিম',
  'https://attacker.supabase.co/storage/v1/object/public/avatars/00000000-0000-0000-0000-00000000000a/1765000000000.jpg'),
  'INVALID_AVATAR', 'another Supabase project''s host rejected');
\else
select pg_temp.ok(true, 'no project origin configured: host check falls back to *.supabase.co (skipped)');
\endif
select public.update_my_profile('করিম', null);
select pg_temp.ok((select avatar_url from public.profiles) is null, 'photo removed');

-- storage policies: write only inside the own folder
select pg_temp.fails($$insert into storage.objects (bucket_id, name, owner) values ('avatars', '00000000-0000-0000-0000-00000000000b/x.jpg', auth.uid())$$, 'row-level security', 'cannot write into another folder');
insert into storage.objects (bucket_id, name, owner) values ('avatars', '00000000-0000-0000-0000-00000000000a/x.jpg', auth.uid());
select pg_temp.ok((select count(*) from storage.objects where bucket_id = 'avatars') = 2, 'sees own objects');
select pg_temp.as_user(:b);
select pg_temp.ok((select count(*) from storage.objects where bucket_id = 'avatars') = 0, 'cannot list other users'' objects');
-- Deletes are not tested here: Storage blocks direct deletes from storage.objects (use the API).
reset role;
rollback;
