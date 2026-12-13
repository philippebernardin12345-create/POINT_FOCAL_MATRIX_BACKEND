create schema if not exists private;

create function public.get_matrix_position_packs()
returns table (position_count integer, donation_wei bigint, gas_wei bigint, total_wei bigint)
language sql immutable set search_path = ''
as $$
  select pack.quantity,
         pack.quantity * 1800000000000000::bigint,
         pack.quantity * 200000000000000::bigint,
         pack.quantity * 2000000000000000::bigint
  from (values (10), (50), (100)) as pack(quantity)
  order by pack.quantity;
$$;

revoke all on function public.get_matrix_position_packs() from public;
grant execute on function public.get_matrix_position_packs() to authenticated;

-- Only the payment verifier may record a confirmed purchase.
create table private.matrix_position_pack_payments (
  transaction_hash text primary key check (transaction_hash ~ '^0x[0-9a-f]{64}$'),
  matrix_member_id uuid not null references public.member_profiles(id) on delete restrict,
  position_count integer not null check (position_count in (10, 50, 100)),
  paid_wei bigint not null check (paid_wei = position_count * 2000000000000000::bigint),
  confirmed_at timestamptz not null
);

create index matrix_position_pack_payments_member_idx
  on private.matrix_position_pack_payments (matrix_member_id);

alter table private.matrix_position_pack_payments enable row level security;
revoke all on private.matrix_position_pack_payments from public, anon, authenticated;

create function public.get_my_matrix_pack_positions()
returns bigint
language sql stable security definer set search_path = ''
as $$
  select coalesce(sum(position_count), 0)
  from private.matrix_position_pack_payments
  where matrix_member_id = (select auth.uid());
$$;

revoke all on function public.get_my_matrix_pack_positions() from public, anon, authenticated;
grant execute on function public.get_my_matrix_pack_positions() to authenticated;
