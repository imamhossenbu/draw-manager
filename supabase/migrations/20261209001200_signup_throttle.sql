-- signup throttle for the `signup` Edge Function.
-- Supabase Auth rejects the synthetic login email (<digits>@phone.drawmanager.app) on public signup
-- because the domain has no mail records, so accounts are created server-side by the `signup`
-- function (admin API). Public signup bypasses GoTrue's own rate limit, so we limit here:
-- at most 5 signups per IP per hour and 200 in total per hour.

create table public.signup_attempts (
  id         bigint generated always as identity primary key,
  ip         text not null,
  created_at timestamptz not null default now()
);
create index signup_attempts_ip_time on public.signup_attempts (ip, created_at);
create index signup_attempts_time on public.signup_attempts (created_at);

alter table public.signup_attempts enable row level security;
revoke all on public.signup_attempts from public, anon, authenticated;
grant select, insert, delete on public.signup_attempts to service_role;

-- returns true and records the attempt when allowed; false when throttled
create or replace function public._signup_allowed(p_ip text) returns boolean
language plpgsql security definer set search_path = '' as $$
declare
  v_ip text := coalesce(nullif(trim(p_ip), ''), 'unknown');
begin
  perform pg_advisory_xact_lock(hashtext('signup'));
  delete from public.signup_attempts where created_at < now() - interval '1 day';
  if (select count(*) from public.signup_attempts
       where ip = v_ip and created_at > now() - interval '1 hour') >= 5 then
    return false;
  end if;
  if (select count(*) from public.signup_attempts
       where created_at > now() - interval '1 hour') >= 200 then
    return false;
  end if;
  insert into public.signup_attempts (ip) values (v_ip);
  return true;
end $$;

revoke execute on function public._signup_allowed(text) from public, anon, authenticated;
grant execute on function public._signup_allowed(text) to service_role;
