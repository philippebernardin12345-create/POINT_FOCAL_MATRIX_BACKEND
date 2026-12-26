-- Internal helper, not a public RPC. Requires identity mapping migration.
begin;
create or replace function private.resolve_active_member(auth_id uuid)
returns uuid
language sql
stable
security invoker
set search_path = ''
as $$
 select i.member_id
 from private.member_auth_identities i
 where i.auth_user_id = auth_id and i.revoked_at is null
$$;
revoke all on function private.resolve_active_member(uuid) from public, anon, authenticated;
commit;
-- Only trusted server code may supply a verified auth user ID.
-- Existing RLS and API authorization remain unchanged until separately migrated.
