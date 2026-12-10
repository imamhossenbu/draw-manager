\ir _helpers.sql
\set a '''00000000-0000-0000-0000-00000000000a'''
\set b '''00000000-0000-0000-0000-00000000000b'''
select pg_temp.new_user(:a, 'করিম', '01712345678');
select pg_temp.new_user(:b, 'রহিম', '01812345678');

select pg_temp.ok((select public and file_size_limit = 2097152 from storage.buckets where id = 'avatars'), 'avatars bucket is public, 2 MB');

-- update_my_profile: own avatars folder only
select pg_temp.as_user(:a);
select public.update_my_profile('করিম', 'https://x.supabase.co/storage/v1/object/public/avatars/00000000-0000-0000-0000-00000000000a/1765000000000.jpg');
select pg_temp.ok((select avatar_url from public.profiles) like '%/avatars/00000000-0000-0000-0000-00000000000a/1765000000000.jpg', 'own avatar URL saved');
select public.update_my_profile('করিম নতুন', (select avatar_url from public.profiles));
select pg_temp.ok((select full_name from public.profiles) = 'করিম নতুন', 'name-only save keeps the current URL');
select pg_temp.fails($$select public.update_my_profile('করিম', 'https://evil.example/a.png')$$, 'INVALID_AVATAR', 'foreign URL rejected');
select pg_temp.fails($$select public.update_my_profile('করিম', 'https://x.supabase.co/storage/v1/object/public/avatars/00000000-0000-0000-0000-00000000000b/1.jpg')$$, 'INVALID_AVATAR', 'another user''s folder rejected');
select public.update_my_profile('করিম', null);
select pg_temp.ok((select avatar_url from public.profiles) is null, 'photo removed');

-- storage policies: write only inside the own folder
select pg_temp.fails($$insert into storage.objects (bucket_id, name, owner) values ('avatars', '00000000-0000-0000-0000-00000000000b/x.jpg', auth.uid())$$, 'row-level security', 'cannot write into another folder');
insert into storage.objects (bucket_id, name, owner) values ('avatars', '00000000-0000-0000-0000-00000000000a/x.jpg', auth.uid());
select pg_temp.ok((select count(*) from storage.objects where bucket_id = 'avatars') = 1, 'sees own object');
select pg_temp.as_user(:b);
select pg_temp.ok((select count(*) from storage.objects where bucket_id = 'avatars') = 0, 'cannot list other users'' objects');
-- Deletes are not tested here: Storage blocks direct deletes from storage.objects (use the API).
reset role;
rollback;
