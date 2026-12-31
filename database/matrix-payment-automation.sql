-- Apply after validating the existing member_profiles and platform-account-linking migrations.
create table public.matrix_km_payments (
  id bigint generated always as identity primary key,
  member_id uuid not null unique references public.member_profiles(id),
  km_id uuid not null references public.member_profiles(id),
  member_wallet text not null check (member_wallet ~ '^0x[0-9a-f]{40}$'),
  km_wallet text not null check (km_wallet ~ '^0x[0-9a-f]{40}$'),
  member_reference text not null unique check (member_reference ~ '^0x[0-9a-f]{64}$'),
  confirmed_tx text unique check (confirmed_tx ~ '^0x[0-9a-f]{64}$'),
  confirmed_at timestamptz,
  check (member_id <> km_id),
  check ((confirmed_tx is null) = (confirmed_at is null))
);
create index matrix_km_waiting on public.matrix_km_payments (km_id, id) where confirmed_tx is null;

create table public.matrix_payment_notifications (
  id bigint generated always as identity primary key,
  member_id uuid not null references public.member_profiles(id),
  kind text not null check (kind in ('km_member', 'km_sponsor', 'surplus_member')),
  transaction_hash text not null,
  created_at timestamptz not null default now(),
  unique (member_id, kind, transaction_hash)
);

alter table public.matrix_km_payments enable row level security;
alter table public.matrix_payment_notifications enable row level security;
revoke all on public.matrix_km_payments, public.matrix_payment_notifications from public, anon, authenticated;
grant select, insert, update on public.matrix_km_payments to service_role;
grant select, insert on public.matrix_payment_notifications to service_role;
grant usage, select on sequence public.matrix_km_payments_id_seq, public.matrix_payment_notifications_id_seq to service_role;

create function public.matrix_confirm_km_payment(p_km uuid, p_payment bigint, p_tx text)
returns boolean
language plpgsql
set search_path = ''
as $$
declare
  item public.matrix_km_payments%rowtype;
begin
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_km::text, 0));
  select * into item from public.matrix_km_payments where km_id = p_km and id = p_payment;
  if not found then return false; end if;
  if item.confirmed_tx is not null then return item.confirmed_tx = p_tx; end if;
  if item.id <> (
    select id from public.matrix_km_payments
    where km_id = p_km and confirmed_tx is null order by id limit 1
  ) then return false; end if;

  update public.matrix_km_payments set confirmed_tx = p_tx, confirmed_at = now() where id = item.id;
  insert into public.matrix_payment_notifications(member_id, kind, transaction_hash)
    values (item.member_id, 'km_member', p_tx), (item.km_id, 'km_sponsor', p_tx)
    on conflict do nothing;
  return true;
end;
$$;
revoke all on function public.matrix_confirm_km_payment(uuid, bigint, text) from public, anon, authenticated;
grant execute on function public.matrix_confirm_km_payment(uuid, bigint, text) to service_role;

alter table public.matrix_payment_notifications
  drop constraint matrix_payment_notifications_kind_check,
  add check (kind in ('km_member', 'km_sponsor', 'surplus_member', 'surplus_root')),
  add column email_claimed_at timestamptz,
  add column email_sent_at timestamptz;
grant update (email_claimed_at, email_sent_at) on public.matrix_payment_notifications to service_role;

create table public.matrix_automation_cursors (
  contract_address text primary key check (contract_address ~ '^0x[0-9a-f]{40}$'),
  next_block bigint not null check (next_block >= 0)
);
alter table public.matrix_automation_cursors enable row level security;
revoke all on public.matrix_automation_cursors from public, anon, authenticated;
grant select, insert, update on public.matrix_automation_cursors to service_role;
