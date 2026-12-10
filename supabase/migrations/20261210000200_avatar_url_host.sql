-- Avatar URLs must point at THIS project's own Storage, and at an object that really exists.
-- 20261210000100 accepted any `*.supabase.co` host, so a member could point co-members'
-- phones at a bucket on another project (IP/timing leak, bypasses our size/MIME limits).
--
-- The project origin (scheme + host) is taken, in order, from:
--   1. the Vault secret `push_url` (the project's functions URL, set per environment);
--   2. app_config.public_base_url (set this when push is not configured, e.g. local dev);
--   3. neither set: any `https://<ref>.supabase.co` host, as before (local dev only).
-- In every case the object `<uid>/<file>` must exist in the `avatars` bucket.

alter table public.app_config add column if not exists public_base_url text
  check (public_base_url is null or public_base_url ~ '^https?://[^/]+$');

-- Returns the project origin, e.g. 'https://abc.supabase.co', or null when it is not known.
create or replace function public._project_origin()
returns text language plpgsql stable security definer set search_path = '' as $$
declare
  u text;
begin
  begin
    select decrypted_secret into u from vault.decrypted_secrets where name = 'push_url';
  exception when others then
    u := null; -- no vault access: fall through to app_config
  end;
  u := substring(coalesce(u, '') from '^(https?://[^/]+)');
  if u is null or u = '' then
    select nullif(trim(public_base_url), '') into u from public.app_config where id = 1;
  end if;
  return rtrim(u, '/');
end $$;

revoke execute on function public._project_origin() from public, anon, authenticated;

create or replace function public.update_my_profile(p_full_name text, p_avatar_url text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v uuid := public._require_auth();
  n text := trim(coalesce(p_full_name, ''));
  cur text;
  origin text;
  prefix text;
  file text;
begin
  if n = '' then
    raise exception 'নাম দিন' using hint = 'INVALID_NAME';
  end if;
  if p_avatar_url is not null then
    select avatar_url into cur from public.profiles where id = v;
    if p_avatar_url is distinct from cur then
      origin := public._project_origin();
      if origin is not null then
        prefix := origin || '/storage/v1/object/public/avatars/' || v::text || '/';
        if left(p_avatar_url, length(prefix)) = prefix then
          file := substr(p_avatar_url, length(prefix) + 1);
        end if;
      else
        file := substring(p_avatar_url from
          ('^https://[a-z0-9]+\.supabase\.co/storage/v1/object/public/avatars/' || v::text || '/([A-Za-z0-9._-]+)$'));
      end if;
      if file is null or file !~ '^[A-Za-z0-9._-]+$' or file in ('.', '..')
         or not exists (select 1 from storage.objects o
                        where o.bucket_id = 'avatars' and o.name = v::text || '/' || file) then
        raise exception 'ছবির ঠিকানা ঠিক নেই' using hint = 'INVALID_AVATAR';
      end if;
    end if;
  end if;
  update public.profiles set full_name = n, avatar_url = p_avatar_url where id = v;
end $$;

revoke execute on function public.update_my_profile(text, text) from public, anon;
grant execute on function public.update_my_profile(text, text) to authenticated, service_role;
