-- Profile photos: a public Storage bucket `avatars`, one folder per user (`<uid>/<timestamp>.jpg`).
-- The app uploads, then saves the public URL with update_my_profile, then removes the old object.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('avatars', 'avatars', true, 2097152, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

-- Writes only inside the caller's own folder. A public bucket serves object URLs without a
-- select policy; this one exists because Storage needs to see a row to delete (or upsert) it,
-- and it is limited to the owner's folder so nobody can list other users' files.
create policy avatars_select_own on storage.objects for select to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);

create policy avatars_insert_own on storage.objects for insert to authenticated
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);

create policy avatars_update_own on storage.objects for update to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text)
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);

create policy avatars_delete_own on storage.objects for delete to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);

-- update_my_profile: a new photo URL must be a public object URL in the caller's own avatars
-- folder. The project host is not known to SQL without hard-coding the project ref, so only
-- the host must be a Supabase project host and the path `/storage/v1/object/public/avatars/<uid>/<file>`.
-- Keeping the URL already stored (a name-only save) is always allowed.
create or replace function public.update_my_profile(p_full_name text, p_avatar_url text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v uuid := public._require_auth();
  n text := trim(coalesce(p_full_name, ''));
  cur text;
begin
  if n = '' then
    raise exception 'নাম দিন' using hint = 'INVALID_NAME';
  end if;
  if p_avatar_url is not null then
    select avatar_url into cur from public.profiles where id = v;
    if p_avatar_url is distinct from cur
       and p_avatar_url !~ ('^https://[a-z0-9]+\.supabase\.co/storage/v1/object/public/avatars/' || v::text || '/[A-Za-z0-9._-]+$') then
      raise exception 'ছবির ঠিকানা ঠিক নেই' using hint = 'INVALID_AVATAR';
    end if;
  end if;
  update public.profiles set full_name = n, avatar_url = p_avatar_url where id = v;
end $$;

revoke execute on function public.update_my_profile(text, text) from public, anon;
grant execute on function public.update_my_profile(text, text) to authenticated, service_role;
