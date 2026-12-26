begin;
create or replace function private.resolve_verified_primary_wallet(auth_id uuid, verified_address text)
returns uuid
language sql stable security invoker set search_path = ''
as $$
 select w.member_id
 from private.member_verified_wallets w
 join private.member_auth_identities i on i.auth_user_id=w.auth_user_id and i.member_id=w.member_id
 where w.auth_user_id=auth_id and w.wallet_address=lower(verified_address)
 and w.purpose='primary' and w.revoked_at is null and i.revoked_at is null
$$;
revoke all on function private.resolve_verified_primary_wallet(uuid,text) from public, anon, authenticated;
commit;
-- Trusted server must obtain verified_address from validated provider identity,
-- never from user-submitted metadata. Backup recovery is a separate flow.
