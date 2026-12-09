-- Auth fixes: audit action, atomic email-code issue/check, server-only phone change.

-- C-1: the audit trail also records manager password resets.
alter table public.activity_log drop constraint activity_log_action_check;
alter table public.activity_log add constraint activity_log_action_check
  check (action in ('insert', 'update', 'delete', 'reset_password'));

-- I-2 / I-3: throttle + void-old + insert in one step, under a per-user lock.
-- Returns the new code id, or null when a send is not allowed
-- (< 60 s since the last send, 5 sends in the last hour, or 10 wrong tries in 24 h).
create or replace function public._email_code_issue(p_user uuid, p_purpose text, p_email text, p_code_hash text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_last timestamptz; v_hour int; v_wrong int; v_id uuid;
begin
  perform pg_advisory_xact_lock(hashtext(p_user::text));
  select max(created_at), count(*) filter (where created_at > now() - interval '1 hour')
    into v_last, v_hour from public.email_codes where user_id = p_user and created_at > now() - interval '1 hour';
  select coalesce(sum(attempts), 0) into v_wrong from public.email_codes
    where user_id = p_user and created_at > now() - interval '24 hours';
  if v_hour >= 5 or v_wrong >= 10 or (v_last is not null and v_last > now() - interval '60 seconds') then
    return null;
  end if;
  update public.email_codes set consumed_at = now()
    where user_id = p_user and purpose = p_purpose and consumed_at is null;
  insert into public.email_codes (user_id, purpose, email, code_hash, expires_at)
  values (p_user, p_purpose, p_email, p_code_hash, now() + interval '10 minutes')
  returning id into v_id;
  return v_id;
end $$;

-- C-2 / I-3: atomic check. Every wrong guess costs exactly one attempt; 5 wrong voids the code;
-- 10 wrong per user per 24 h (across all codes) makes every check fail.
create or replace function public._email_code_check(p_user uuid, p_purpose text, p_code_hash text)
returns boolean language plpgsql security definer set search_path = '' as $$
declare v_row public.email_codes; v_wrong int;
begin
  perform pg_advisory_xact_lock(hashtext(p_user::text));
  select coalesce(sum(attempts), 0) into v_wrong from public.email_codes
    where user_id = p_user and created_at > now() - interval '24 hours';
  if v_wrong >= 10 then return false; end if;
  select * into v_row from public.email_codes
    where user_id = p_user and purpose = p_purpose and consumed_at is null
    order by created_at desc limit 1 for update;
  if not found or v_row.attempts >= 5 or v_row.expires_at < now() then return false; end if;
  if v_row.code_hash = p_code_hash then
    update public.email_codes set consumed_at = now() where id = v_row.id;
    return true;
  end if;
  update public.email_codes set attempts = attempts + 1,
    consumed_at = case when attempts + 1 >= 5 then now() else consumed_at end
    where id = v_row.id;
  return false;
end $$;

-- I-4 / I-5: phone change is server-side only (the Edge Function verifies the password first).
drop function public.change_my_phone(text);
create or replace function public._change_phone(p_user uuid, p_new_phone text) returns text
language plpgsql security definer set search_path = '' as $$
declare v_phone text := public.normalize_phone(p_new_phone); v_old text;
begin
  select phone into v_old from public.profiles where id = p_user;
  if v_old is null then raise exception 'অ্যাকাউন্ট পাওয়া যায়নি' using hint = 'NOT_FOUND'; end if;
  if v_old = v_phone then return v_old; end if;
  begin
    update public.profiles set phone = v_phone where id = p_user;
  exception when unique_violation then
    raise exception 'এই ফোন নম্বর আগেই নেওয়া হয়েছে' using hint = 'PHONE_TAKEN';
  end;
  update public.committee_members set phone = v_phone where user_id = p_user;
  return v_old;
end $$;

revoke execute on function public._email_code_issue(uuid, text, text, text), public._email_code_check(uuid, text, text),
  public._change_phone(uuid, text) from public, anon, authenticated;
grant execute on function public._email_code_issue(uuid, text, text, text), public._email_code_check(uuid, text, text),
  public._change_phone(uuid, text) to service_role;
-- M-1: the Edge Functions normalize phones with the SQL function.
grant execute on function public.normalize_phone(text) to service_role;
