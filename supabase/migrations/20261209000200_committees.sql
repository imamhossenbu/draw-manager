-- Committees, members, shares and the join flow.

create type public.committee_status as enum ('setup', 'running', 'finished');
create type public.member_status as enum ('pending', 'approved', 'rejected', 'removed');
create type public.member_role as enum ('manager', 'member');
create type public.cadence_kind as enum ('every_n_days', 'monthly_day');
create type public.unpaid_rule as enum ('exclude', 'warn');

create table public.committees (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  installment int not null check (installment > 0),
  cadence public.cadence_kind not null,
  cadence_value int not null,
  first_draw_date date not null,
  unpaid_rule public.unpaid_rule not null default 'exclude',
  join_code text not null unique,
  status public.committee_status not null default 'setup',
  is_blocked boolean not null default false,
  manager_id uuid not null references public.profiles(id),
  archived_by_manager boolean not null default false,
  created_at timestamptz not null default now(),
  started_at timestamptz
);

create table public.committee_members (
  id uuid primary key default gen_random_uuid(),
  committee_id uuid not null references public.committees(id) on delete cascade,
  user_id uuid references public.profiles(id),
  display_name text not null,
  phone text,
  role public.member_role not null default 'member',
  status public.member_status not null default 'approved',
  requested_at timestamptz not null default now(),
  approved_at timestamptz
);
create unique index committee_members_committee_user_uq
  on public.committee_members (committee_id, user_id) where user_id is not null;
create index committee_members_user_idx on public.committee_members (user_id);

create table public.shares (
  id uuid primary key default gen_random_uuid(),
  committee_id uuid not null references public.committees(id) on delete cascade,
  member_id uuid not null references public.committee_members(id) on delete cascade,
  label text not null,
  created_at timestamptz not null default now()
);
create index shares_member_idx on public.shares (member_id);
create index shares_committee_idx on public.shares (committee_id);

-- ---------- helpers ----------
create or replace function public.is_committee_member(c uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.committee_members
    where committee_id = c and user_id = auth.uid() and status = 'approved');
$$;

create or replace function public.is_committee_manager(c uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.committee_members
    where committee_id = c and user_id = auth.uid() and status = 'approved' and role = 'manager');
$$;

create or replace function public._is_pending_in(c uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.committee_members
    where committee_id = c and user_id = auth.uid() and status = 'pending');
$$;

create or replace function public._assert_manager(c uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare v_blocked boolean;
begin
  perform public._require_auth();
  if not public.is_committee_manager(c) then
    raise exception 'Only the manager can do this' using hint = 'NOT_MANAGER';
  end if;
  select is_blocked into v_blocked from public.committees where id = c;
  if v_blocked then
    raise exception 'This committee is blocked' using hint = 'COMMITTEE_BLOCKED';
  end if;
end $$;

create or replace function public._gen_join_code() returns text
language plpgsql security definer set search_path = '' as $$
declare
  alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  b bytea; code text;
begin
  loop
    b := extensions.gen_random_bytes(4);
    code := 'DRW-';
    for i in 0..3 loop
      code := code || substr(alphabet, (get_byte(b, i) % 32) + 1, 1);
    end loop;
    exit when not exists (select 1 from public.committees where join_code = code);
  end loop;
  return code;
end $$;

-- adds p_count shares to a member, labelling with Bangla digits
create or replace function public._add_shares(p_member uuid, p_count int) returns int
language plpgsql security definer set search_path = '' as $$
declare
  m public.committee_members;
  v_n int; v_idx int := 0; v_label text;
begin
  select * into m from public.committee_members where id = p_member;
  select count(*) into v_n from public.shares where member_id = p_member;
  if v_n = 1 and p_count > 0 then
    update public.shares set label = m.display_name || '-১'
      where member_id = p_member and label = m.display_name;
    v_idx := 1;
  end if;
  v_idx := greatest(v_idx, v_n);
  for i in 1..p_count loop
    loop
      v_idx := v_idx + 1;
      v_label := m.display_name || '-' || translate(v_idx::text, '0123456789', '০১২৩৪৫৬৭৮৯');
      exit when not exists (select 1 from public.shares where member_id = p_member and label = v_label);
    end loop;
    if v_n + p_count = 1 then v_label := m.display_name; end if;
    insert into public.shares (committee_id, member_id, label) values (m.committee_id, p_member, v_label);
  end loop;
  return v_n + p_count;
end $$;

-- ---------- RLS (select only; all writes via RPC) ----------
alter table public.committees enable row level security;
alter table public.committee_members enable row level security;
alter table public.shares enable row level security;

create policy committees_select on public.committees for select to authenticated
  using (public.is_committee_member(id) or public._is_pending_in(id));
create policy committee_members_select on public.committee_members for select to authenticated
  using (user_id = auth.uid() or public.is_committee_member(committee_id));
create policy shares_select on public.shares for select to authenticated
  using (public.is_committee_member(committee_id));

grant select, insert, update, delete on public.committees to authenticated, service_role;
grant select, insert, update, delete on public.committee_members to authenticated, service_role;
grant select, insert, update, delete on public.shares to authenticated, service_role;

-- ---------- RPCs ----------
create or replace function public.create_committee(p_name text, p_installment int, p_cadence public.cadence_kind,
  p_cadence_value int, p_first_draw date, p_unpaid_rule public.unpaid_rule) returns uuid
language plpgsql security definer set search_path = '' as $$
declare u uuid := public._require_auth(); v_name text := nullif(btrim(coalesce(p_name, '')), ''); v_id uuid; v_pname text;
begin
  if v_name is null then raise exception 'Committee name is required' using hint = 'INVALID_NAME'; end if;
  if p_installment is null or p_installment <= 0 then raise exception 'Installment must be positive' using hint = 'INVALID_AMOUNT'; end if;
  if p_cadence_value is null or p_first_draw is null
     or (p_cadence = 'monthly_day' and p_cadence_value not between 1 and 31)
     or (p_cadence = 'every_n_days' and p_cadence_value < 1) then
    raise exception 'Invalid cadence' using hint = 'INVALID_CADENCE';
  end if;
  select full_name into v_pname from public.profiles where id = u;
  insert into public.committees (name, installment, cadence, cadence_value, first_draw_date, unpaid_rule, join_code, manager_id)
    values (v_name, p_installment, p_cadence, p_cadence_value, p_first_draw, coalesce(p_unpaid_rule, 'exclude'),
            public._gen_join_code(), u) returning id into v_id;
  insert into public.committee_members (committee_id, user_id, display_name, phone, role, status, approved_at)
    select v_id, u, coalesce(nullif(v_pname, ''), 'Manager'), phone, 'manager', 'approved', now() from public.profiles where id = u;
  return v_id;
end $$;

create or replace function public.preview_join_code(p_code text)
returns table(committee_id uuid, name text, manager_name text, installment int, status public.committee_status)
language plpgsql security definer set search_path = '' as $$
begin
  perform public._require_auth();
  return query select c.id, c.name, p.full_name, c.installment, c.status
    from public.committees c join public.profiles p on p.id = c.manager_id
    where c.join_code = upper(btrim(coalesce(p_code, '')));
  if not found then raise exception 'Invalid join code' using hint = 'INVALID_CODE'; end if;
end $$;

create or replace function public.request_join(p_code text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare u uuid := public._require_auth(); c public.committees; m public.committee_members; p public.profiles;
begin
  select * into c from public.committees where join_code = upper(btrim(coalesce(p_code, '')));
  if not found then raise exception 'Invalid join code' using hint = 'INVALID_CODE'; end if;
  if c.is_blocked then raise exception 'This committee is blocked' using hint = 'COMMITTEE_BLOCKED'; end if;
  select * into m from public.committee_members where committee_id = c.id and user_id = u;
  if found then
    if m.status in ('pending', 'approved') then
      raise exception 'Already a member or pending' using hint = 'ALREADY_MEMBER';
    end if;
    update public.committee_members set status = 'pending', requested_at = now(), approved_at = null where id = m.id;
    return m.id;
  end if;
  select * into p from public.profiles where id = u;
  insert into public.committee_members (committee_id, user_id, display_name, phone, role, status)
    values (c.id, u, p.full_name, p.phone, 'member', 'pending') returning id into m.id;
  return m.id;
end $$;

create or replace function public.pending_join_requests(p_committee uuid)
returns table(member_id uuid, user_id uuid, display_name text, phone text, requested_at timestamptz,
              offline_match_id uuid, offline_match_name text)
language plpgsql security definer set search_path = '' as $$
begin
  perform public._assert_manager(p_committee);
  return query
    select r.id, r.user_id, r.display_name, r.phone, r.requested_at, o.id, o.display_name
    from public.committee_members r
    left join lateral (select x.id, x.display_name from public.committee_members x
        where x.committee_id = r.committee_id and x.user_id is null and x.status = 'approved'
          and x.phone is not null and x.phone = r.phone limit 1) o on true
    where r.committee_id = p_committee and r.status = 'pending'
    order by r.requested_at;
end $$;

create or replace function public.respond_join_request(p_member uuid, p_approve boolean,
  p_shares int default 1, p_link_offline uuid default null) returns void
language plpgsql security definer set search_path = '' as $$
declare r public.committee_members; o public.committee_members; c public.committees; v_target uuid;
begin
  perform public._require_auth();
  select * into r from public.committee_members where id = p_member;
  if not found then raise exception 'Request not found' using hint = 'NOT_MEMBER'; end if;
  perform public._assert_manager(r.committee_id);
  if r.status <> 'pending' then raise exception 'Not a pending request' using hint = 'NOT_MEMBER'; end if;
  if not p_approve then
    update public.committee_members set status = 'rejected' where id = p_member;
    return;
  end if;
  select * into c from public.committees where id = r.committee_id;
  if c.status <> 'setup' and coalesce(p_shares, 0) > 0 then
    raise exception 'Committee already running' using hint = 'COMMITTEE_RUNNING';
  end if;
  if coalesce(p_shares, 0) < 0 then raise exception 'Invalid share count' using hint = 'INVALID_COUNT'; end if;
  if p_link_offline is not null then
    select * into o from public.committee_members
      where id = p_link_offline and committee_id = r.committee_id and user_id is null;
    if not found then raise exception 'Offline member not found' using hint = 'NOT_MEMBER'; end if;
    delete from public.committee_members where id = r.id;
    update public.committee_members set user_id = r.user_id, status = 'approved',
      approved_at = coalesce(approved_at, now()), phone = coalesce(phone, r.phone) where id = o.id;
    v_target := o.id;
  else
    update public.committee_members set status = 'approved', approved_at = now() where id = r.id;
    v_target := r.id;
  end if;
  if coalesce(p_shares, 0) > 0 then perform public._add_shares(v_target, p_shares); end if;
end $$;

create or replace function public.add_offline_member(p_committee uuid, p_name text, p_phone text default null,
  p_shares int default 1) returns uuid
language plpgsql security definer set search_path = '' as $$
declare v_name text := nullif(btrim(coalesce(p_name, '')), ''); v_id uuid; v_status public.committee_status;
begin
  perform public._assert_manager(p_committee);
  if v_name is null then raise exception 'Name is required' using hint = 'INVALID_NAME'; end if;
  if coalesce(p_shares, 0) < 0 then raise exception 'Invalid share count' using hint = 'INVALID_COUNT'; end if;
  select status into v_status from public.committees where id = p_committee;
  if v_status <> 'setup' and coalesce(p_shares, 0) > 0 then
    raise exception 'Committee already running' using hint = 'COMMITTEE_RUNNING';
  end if;
  insert into public.committee_members (committee_id, user_id, display_name, phone, role, status, approved_at)
    values (p_committee, null, v_name, case when nullif(btrim(coalesce(p_phone, '')), '') is null then null
            else public.normalize_phone(p_phone) end, 'member', 'approved', now())
    returning id into v_id;
  if coalesce(p_shares, 0) > 0 then perform public._add_shares(v_id, p_shares); end if;
  return v_id;
end $$;

create or replace function public.add_shares(p_member uuid, p_count int) returns int
language plpgsql security definer set search_path = '' as $$
declare m public.committee_members; v_status public.committee_status;
begin
  perform public._require_auth();
  select * into m from public.committee_members where id = p_member;
  if not found or m.status <> 'approved' then raise exception 'Member not found' using hint = 'NOT_MEMBER'; end if;
  perform public._assert_manager(m.committee_id);
  if p_count is null or p_count <= 0 then raise exception 'Invalid share count' using hint = 'INVALID_COUNT'; end if;
  select status into v_status from public.committees where id = m.committee_id;
  if v_status <> 'setup' then raise exception 'Committee already running' using hint = 'COMMITTEE_RUNNING'; end if;
  return public._add_shares(p_member, p_count);
end $$;

create or replace function public.rename_share(p_share uuid, p_label text) returns void
language plpgsql security definer set search_path = '' as $$
declare s public.shares; v_label text := nullif(btrim(coalesce(p_label, '')), '');
begin
  perform public._require_auth();
  select * into s from public.shares where id = p_share;
  if not found then raise exception 'Share not found' using hint = 'NOT_MEMBER'; end if;
  perform public._assert_manager(s.committee_id);
  if v_label is null then raise exception 'Name is required' using hint = 'INVALID_NAME'; end if;
  update public.shares set label = v_label where id = p_share;
end $$;

create or replace function public.remove_share(p_share uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare s public.shares; v_status public.committee_status;
begin
  perform public._require_auth();
  select * into s from public.shares where id = p_share;
  if not found then raise exception 'Share not found' using hint = 'NOT_MEMBER'; end if;
  perform public._assert_manager(s.committee_id);
  select status into v_status from public.committees where id = s.committee_id;
  if v_status <> 'setup' then raise exception 'Committee already started' using hint = 'COMMITTEE_NOT_SETUP'; end if;
  delete from public.shares where id = p_share;
end $$;

create or replace function public.regenerate_join_code(p_committee uuid) returns text
language plpgsql security definer set search_path = '' as $$
declare v text;
begin
  perform public._assert_manager(p_committee);
  v := public._gen_join_code();
  update public.committees set join_code = v where id = p_committee;
  return v;
end $$;

create or replace function public.update_committee(p_committee uuid, p_name text, p_unpaid_rule public.unpaid_rule) returns void
language plpgsql security definer set search_path = '' as $$
declare v_name text := nullif(btrim(coalesce(p_name, '')), '');
begin
  perform public._assert_manager(p_committee);
  if v_name is null then raise exception 'Committee name is required' using hint = 'INVALID_NAME'; end if;
  update public.committees set name = v_name, unpaid_rule = coalesce(p_unpaid_rule, unpaid_rule) where id = p_committee;
end $$;

create or replace function public.delete_committee(p_committee uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare v_status public.committee_status;
begin
  perform public._assert_manager(p_committee);
  select status into v_status from public.committees where id = p_committee;
  if v_status <> 'setup' then raise exception 'Committee already started' using hint = 'COMMITTEE_NOT_SETUP'; end if;
  delete from public.committees where id = p_committee;
end $$;

create or replace function public.set_archived(p_committee uuid, p_archived boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public._assert_manager(p_committee);
  update public.committees set archived_by_manager = coalesce(p_archived, false) where id = p_committee;
end $$;

-- ---------- execute grants ----------
revoke execute on function public._assert_manager(uuid), public._gen_join_code(), public._add_shares(uuid, int),
  public._is_pending_in(uuid) from public, anon, authenticated;
revoke execute on function public.is_committee_member(uuid), public.is_committee_manager(uuid) from public, anon;
grant execute on function public.is_committee_member(uuid), public.is_committee_manager(uuid) to authenticated, service_role;
grant execute on function public._is_pending_in(uuid) to authenticated;

do $$
declare f text;
begin
  foreach f in array array[
    'create_committee(text,int,public.cadence_kind,int,date,public.unpaid_rule)',
    'preview_join_code(text)', 'request_join(text)', 'pending_join_requests(uuid)',
    'respond_join_request(uuid,boolean,int,uuid)', 'add_offline_member(uuid,text,text,int)',
    'add_shares(uuid,int)', 'rename_share(uuid,text)', 'remove_share(uuid)', 'regenerate_join_code(uuid)',
    'update_committee(uuid,text,public.unpaid_rule)', 'delete_committee(uuid)', 'set_archived(uuid,boolean)']
  loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated, service_role', f);
  end loop;
end $$;
