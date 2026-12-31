-- Draft for staging review; not applied to production.
begin;
create table private.member_auth_identities (
  auth_user_id uuid primary key references auth.users(id) on delete restrict,
  member_id uuid not null references public.member_profiles(id) on delete restrict,
  created_at timestamptz not null default now(),
  revoked_at timestamptz,
  constraint valid_revocation check (revoked_at is null or revoked_at >= created_at)
);
create index member_auth_identities_member_idx on private.member_auth_identities(member_id);
alter table private.member_auth_identities enable row level security;
revoke all on private.member_auth_identities from public, anon, authenticated;

-- Preserve existing identities; this does not verify their wallet addresses.
insert into private.member_auth_identities(auth_user_id, member_id)
select id, id from public.member_profiles;

-- Verify every existing member has its original authentication mapping.
do $$
begin
  if exists (
    select 1 from public.member_profiles p
    where not exists (
      select 1 from private.member_auth_identities i
      where i.auth_user_id = p.id and i.member_id = p.id and i.revoked_at is null
    )
  ) then
    raise exception 'MEMBER_IDENTITY_BACKFILL_INCOMPLETE';
  end if;
end $$;
commit;

-- Deliberately not changing existing triggers, RLS or foreign keys.
-- Before rollout: handle concurrent legacy registration, inspect all ownership
-- policies, verify Web3 identity claims, implement secure linking and recovery,
-- and test in a staging database. Do not grant client access to this table.
