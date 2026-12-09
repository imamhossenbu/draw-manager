-- Installments (payments) and the public change log.
create table public.payments (
  id uuid primary key default gen_random_uuid(),
  committee_id uuid not null references public.committees(id) on delete cascade,
  round_id uuid not null references public.rounds(id) on delete cascade,
  share_id uuid not null references public.shares(id) on delete cascade,
  amount int not null check (amount > 0),
  paid_on date not null,
  method text not null check (method in ('cash','bkash','nagad','rocket','bank','other')),
  txn_id text,
  note text,
  recorded_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (round_id, share_id)
);
create trigger payments_updated_at before update on public.payments
  for each row execute function public.set_updated_at();

-- No txn_id / note here: this log is readable by every approved member.
create table public.payment_log (
  id uuid primary key default gen_random_uuid(),
  committee_id uuid not null references public.committees(id) on delete cascade,
  round_id uuid,
  share_id uuid,
  actor_id uuid,
  action text not null check (action in ('insert','update','delete')),
  amount int,
  paid_on date,
  old_paid_on date,
  method text,
  at timestamptz not null default now()
);
create index payment_log_committee_idx on public.payment_log (committee_id, at desc);

alter table public.payments enable row level security;
alter table public.payment_log enable row level security;

create policy payments_select on public.payments for select to authenticated
  using (
    public.is_committee_manager(committee_id)
    or exists (select 1 from public.shares s join public.committee_members m on m.id = s.member_id
               where s.id = payments.share_id and m.user_id = auth.uid())
  );
create policy payment_log_select on public.payment_log for select to authenticated
  using (public.is_committee_member(committee_id));
grant select, insert, update, delete on public.payments to authenticated, service_role;
grant select, insert, update, delete on public.payment_log to authenticated, service_role;

create or replace function public._payments_log() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'DELETE' then
    insert into public.payment_log (committee_id, round_id, share_id, actor_id, action, amount, paid_on, method)
    values (old.committee_id, old.round_id, old.share_id, auth.uid(), 'delete', old.amount, old.paid_on, old.method);
    return old;
  elsif tg_op = 'UPDATE' then
    insert into public.payment_log (committee_id, round_id, share_id, actor_id, action, amount, paid_on, old_paid_on, method)
    values (new.committee_id, new.round_id, new.share_id, auth.uid(), 'update', new.amount, new.paid_on, old.paid_on, new.method);
    return new;
  end if;
  insert into public.payment_log (committee_id, round_id, share_id, actor_id, action, amount, paid_on, method)
  values (new.committee_id, new.round_id, new.share_id, auth.uid(), 'insert', new.amount, new.paid_on, new.method);
  return new;
end $$;
create trigger payments_log after insert or update or delete on public.payments
  for each row execute function public._payments_log();

-- Shared validation for writes; returns the committee installment.
create or replace function public._payment_guard(p_committee uuid, p_paid_on date, p_method text) returns int
language plpgsql security definer set search_path = '' as $$
declare c public.committees;
begin
  perform public._assert_manager(p_committee);
  select * into c from public.committees where id = p_committee;
  if c.status = 'setup' then raise exception 'Committee has not started' using hint = 'COMMITTEE_NOT_RUNNING'; end if;
  if p_paid_on is null then raise exception 'Date is required' using hint = 'INVALID_DATE'; end if;
  if p_method is null or p_method not in ('cash','bkash','nagad','rocket','bank','other') then
    raise exception 'Invalid payment method' using hint = 'INVALID_METHOD';
  end if;
  return c.installment;
end $$;

create or replace function public.record_payment(p_round uuid, p_share uuid, p_paid_on date, p_method text,
  p_txn text default null, p_note text default null) returns uuid
language plpgsql security definer set search_path = '' as $$
declare r public.rounds; s public.shares; v_amount int; v_id uuid;
begin
  perform public._require_auth();
  select * into r from public.rounds where id = p_round;
  select * into s from public.shares where id = p_share;
  if r.id is null or s.id is null then raise exception 'Round or share not found' using hint = 'NOT_MEMBER'; end if;
  if r.committee_id <> s.committee_id then raise exception 'Share is not in this committee' using hint = 'NOT_MEMBER'; end if;
  v_amount := public._payment_guard(r.committee_id, p_paid_on, p_method);
  begin
    insert into public.payments (committee_id, round_id, share_id, amount, paid_on, method, txn_id, note, recorded_by)
    values (r.committee_id, p_round, p_share, v_amount, p_paid_on, p_method, p_txn, p_note, auth.uid())
    returning id into v_id;
  exception when unique_violation then
    raise exception 'Already paid' using hint = 'ALREADY_PAID';
  end;
  return v_id;
end $$;

create or replace function public.record_payments_bulk(p_round uuid, p_shares uuid[], p_paid_on date, p_method text) returns int
language plpgsql security definer set search_path = '' as $$
declare r public.rounds; v_amount int; v_n int;
begin
  perform public._require_auth();
  select * into r from public.rounds where id = p_round;
  if r.id is null then raise exception 'Round not found' using hint = 'NOT_MEMBER'; end if;
  v_amount := public._payment_guard(r.committee_id, p_paid_on, p_method);
  if exists (select 1 from unnest(p_shares) u(id)
             where not exists (select 1 from public.shares s where s.id = u.id and s.committee_id = r.committee_id)) then
    raise exception 'Share is not in this committee' using hint = 'NOT_MEMBER';
  end if;
  insert into public.payments (committee_id, round_id, share_id, amount, paid_on, method, recorded_by)
    select r.committee_id, p_round, x, v_amount, p_paid_on, p_method, auth.uid()
    from (select distinct unnest(p_shares) x) d
    on conflict (round_id, share_id) do nothing;
  get diagnostics v_n = row_count;
  return v_n;
end $$;

create or replace function public.update_payment(p_payment uuid, p_paid_on date, p_method text, p_txn text, p_note text) returns void
language plpgsql security definer set search_path = '' as $$
declare p public.payments; rs public.round_status;
begin
  perform public._require_auth();
  select * into p from public.payments where id = p_payment;
  if not found then raise exception 'Payment not found' using hint = 'NOT_MANAGER'; end if;
  perform public._payment_guard(p.committee_id, p_paid_on, p_method);
  select status into rs from public.rounds where id = p.round_id;
  if rs = 'drawn' then raise exception 'Round already drawn' using hint = 'ROUND_DRAWN'; end if;
  update public.payments set paid_on = p_paid_on, method = p_method, txn_id = p_txn, note = p_note where id = p_payment;
end $$;

create or replace function public.delete_payment(p_payment uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare p public.payments; rs public.round_status;
begin
  perform public._require_auth();
  select * into p from public.payments where id = p_payment;
  if not found then raise exception 'Payment not found' using hint = 'NOT_MANAGER'; end if;
  perform public._assert_manager(p.committee_id);
  if (select status from public.committees where id = p.committee_id) = 'setup' then
    raise exception 'Committee has not started' using hint = 'COMMITTEE_NOT_RUNNING';
  end if;
  select status into rs from public.rounds where id = p.round_id;
  if rs = 'drawn' then raise exception 'Round already drawn' using hint = 'ROUND_DRAWN'; end if;
  delete from public.payments where id = p_payment;
end $$;

create or replace function public.round_payment_status(p_round uuid)
returns table(share_id uuid, label text, member_id uuid, paid boolean)
language plpgsql security definer set search_path = '' as $$
declare v_c uuid;
begin
  perform public._require_auth();
  select committee_id into v_c from public.rounds where id = p_round;
  if v_c is null or not public.is_committee_member(v_c) then
    raise exception 'Not a member of this committee' using hint = 'NOT_MEMBER';
  end if;
  return query
    select s.id, s.label, s.member_id,
           exists (select 1 from public.payments p where p.round_id = p_round and p.share_id = s.id)
    from public.shares s where s.committee_id = v_c
    order by s.label, s.id;
end $$;

revoke execute on function public.record_payment(uuid, uuid, date, text, text, text),
  public.record_payments_bulk(uuid, uuid[], date, text),
  public.update_payment(uuid, date, text, text, text),
  public.delete_payment(uuid),
  public.round_payment_status(uuid),
  public._payment_guard(uuid, date, text),
  public._payments_log() from public, anon;
grant execute on function public.record_payment(uuid, uuid, date, text, text, text),
  public.record_payments_bulk(uuid, uuid[], date, text),
  public.update_payment(uuid, date, text, text, text),
  public.delete_payment(uuid),
  public.round_payment_status(uuid) to authenticated, service_role;
