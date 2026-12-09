-- Task 7: share transfer, admin manager change, committee block, manager password-reset rule.
-- request_join already raises COMMITTEE_BLOCKED (0200); _assert_manager checks blocked too.

create table public.share_transfers (
  id           uuid primary key default gen_random_uuid(),
  committee_id uuid not null references public.committees(id) on delete cascade,
  share_id     uuid not null references public.shares(id) on delete cascade,
  from_member  uuid not null references public.committee_members(id),
  to_member    uuid not null references public.committee_members(id),
  at           timestamptz not null default now(),
  by           uuid references public.profiles(id)
);
create index share_transfers_committee_idx on public.share_transfers (committee_id, at);
create index share_transfers_share_idx on public.share_transfers (share_id);

alter table public.share_transfers enable row level security;
create policy share_transfers_select on public.share_transfers for select to authenticated
  using (public.is_committee_member(committee_id));
grant select, insert, update, delete on public.share_transfers to authenticated, service_role;

create or replace function public.transfer_share(p_share uuid, p_to_member uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare s public.shares; t public.committee_members;
begin
  perform public._require_auth();
  select * into s from public.shares where id = p_share for update;
  if not found then raise exception 'Share not found' using hint = 'NOT_MEMBER'; end if;
  perform public._assert_manager(s.committee_id);
  select * into t from public.committee_members where id = p_to_member;
  if not found or t.committee_id <> s.committee_id or t.status <> 'approved' then
    raise exception 'Target must be an approved member of this committee' using hint = 'NOT_MEMBER';
  end if;
  if t.id = s.member_id then raise exception 'Share already belongs to this member' using hint = 'SAME_MEMBER'; end if;
  insert into public.share_transfers (committee_id, share_id, from_member, to_member, by)
  values (s.committee_id, s.id, s.member_id, t.id, auth.uid());
  update public.shares set member_id = t.id where id = s.id;
end $$;

create or replace function public.admin_set_manager(p_committee uuid, p_member uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare m public.committee_members;
begin
  select * into m from public.committee_members where id = p_member;
  if not found or m.committee_id <> p_committee or m.status <> 'approved' or m.user_id is null then
    raise exception 'Target must be an approved app member of this committee' using hint = 'NOT_MEMBER';
  end if;
  perform 1 from public.committees where id = p_committee for no key update;
  update public.committee_members set role = 'member'
    where committee_id = p_committee and role = 'manager' and id <> m.id;
  update public.committee_members set role = 'manager' where id = m.id;
  update public.committees set manager_id = m.user_id where id = p_committee;
end $$;

create or replace function public.set_committee_blocked(p_committee uuid, p_blocked boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  update public.committees set is_blocked = coalesce(p_blocked, false) where id = p_committee;
  if not found then raise exception 'Committee not found' using hint = 'NOT_MEMBER'; end if;
end $$;

create or replace function public.can_manager_reset_password(p_committee uuid, p_user uuid) returns boolean
language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null or p_user is null or p_user = auth.uid() then return false; end if;
  if not public.is_committee_manager(p_committee) then return false; end if;
  if not exists (select 1 from public.committee_members
    where committee_id = p_committee and user_id = p_user and status = 'approved') then return false; end if;
  if exists (select 1 from public.committee_members m join public.committees c on c.id = m.committee_id
    where m.user_id = p_user and m.status in ('pending', 'approved') and c.manager_id is distinct from auth.uid()) then
    return false;
  end if;
  return exists (select 1 from public.profiles where id = p_user and not email_verified);
end $$;

revoke execute on function public.transfer_share(uuid, uuid), public.can_manager_reset_password(uuid, uuid),
  public.admin_set_manager(uuid, uuid), public.set_committee_blocked(uuid, boolean) from public, anon, authenticated;
grant execute on function public.transfer_share(uuid, uuid), public.can_manager_reset_password(uuid, uuid) to authenticated, service_role;
grant execute on function public.admin_set_manager(uuid, uuid), public.set_committee_blocked(uuid, boolean) to service_role;
