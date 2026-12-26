-- Draft only. Requires verified provider/session, revised auth trigger and
-- trusted server invocation. Never expose to authenticated clients.
begin;
create or replace function private.create_web3_member(auth_id uuid, verified_address text, member_name text, invitation text)
returns uuid language plpgsql security invoker set search_path = ''
as $$
declare sponsor uuid; root_id uuid; code text; address text := lower(verified_address);
begin
 if auth_id is null or address is null or address !~ '^0x[0-9a-f]{40}$' or member_name is null or length(trim(member_name)) not between 1 and 80 then
 raise exception 'INVALID_REGISTRATION';
 end if;
 perform 1 from auth.users where id=auth_id for update;
 if not found then raise exception 'UNKNOWN_AUTH_USER'; end if;
 if exists(select 1 from private.member_auth_identities where auth_user_id=auth_id) or exists(select 1 from public.member_profiles where id=auth_id) then
 raise exception 'IDENTITY_ALREADY_REGISTERED';
 end if;
 select r.sponsor_id,r.root_user_id into strict sponsor,root_id from private.resolve_web3_invitation(invitation) r;
 code := upper(substr(replace(pg_catalog.gen_random_uuid()::text,'-',''),1,8));
 insert into public.member_profiles(id,member_code,display_name,wallet_address,wallet_network,sponsor_id,root_user_id,account_status)
 values(auth_id,code,trim(member_name),address,'BEP-20',sponsor,root_id,'pending');
 insert into private.member_auth_identities(auth_user_id,member_id) values(auth_id,auth_id);
 insert into private.member_verified_wallets(wallet_address,member_id,auth_user_id,purpose) values(address,auth_id,auth_id,'primary');
 return auth_id;
end $$;
revoke all on function private.create_web3_member(uuid,text,text,text) from public,anon,authenticated;
commit;
-- Unique conflicts roll back the entire operation; retry code collisions only
-- after identifying the violated constraint. No activation or payment here.
