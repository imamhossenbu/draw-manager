-- supabase-js cannot sign a user out by id, so Edge Functions use this (service_role only).
-- Deleting auth.sessions cascades to refresh_tokens: no new access tokens can be minted.
create or replace function public._revoke_user_sessions(p_user uuid) returns void
language sql security definer set search_path = '' as $$
  delete from auth.sessions where user_id = p_user;
$$;
revoke execute on function public._revoke_user_sessions(uuid) from public, anon, authenticated;
grant execute on function public._revoke_user_sessions(uuid) to service_role;
