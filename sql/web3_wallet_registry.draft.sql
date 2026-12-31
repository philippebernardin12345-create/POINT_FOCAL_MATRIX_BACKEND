-- Draft; no legacy wallet is automatically trusted or imported.
begin;
alter table private.member_auth_identities add constraint member_auth_identity_pair_unique unique (auth_user_id, member_id);
create table private.member_verified_wallets (
 wallet_address text primary key check (wallet_address ~ '^0x[0-9a-f]{40}$'),
 member_id uuid not null references public.member_profiles(id) on delete restrict,
 auth_user_id uuid not null,
 foreign key (auth_user_id, member_id) references private.member_auth_identities(auth_user_id, member_id) on delete restrict,
 purpose text not null check (purpose in ('primary','backup')),
 verified_at timestamptz not null default now(),
 revoked_at timestamptz,
 check (revoked_at is null or revoked_at >= verified_at)
);
create unique index member_one_primary_wallet on private.member_verified_wallets(member_id) where purpose='primary' and revoked_at is null;
create unique index member_one_backup_wallet on private.member_verified_wallets(member_id) where purpose='backup' and revoked_at is null;
alter table private.member_verified_wallets enable row level security;
revoke all on private.member_verified_wallets from public, anon, authenticated;
commit;
-- Trusted registration must verify ownership, ensure auth mapping belongs to
-- the same member, and enforce atomic writes. Rotation/recovery not implemented.
-- Revoked addresses remain reserved pending an explicit reassignment policy.
