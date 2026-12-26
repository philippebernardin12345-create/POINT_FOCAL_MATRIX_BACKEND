-- Test-only RPC, callable exclusively by trusted server role after CAPTCHA.
begin;
create or replace function public.matrix_register_verified_test(p_user uuid,p_session uuid,p_name text,p_invitation text)
returns uuid language plpgsql security invoker set search_path='' as $$
declare addr text; n integer;
begin
if not exists(select 1 from auth.sessions s join auth.mfa_amr_claims a on a.session_id=s.id where s.id=p_session and s.user_id=p_user and (s.not_after is null or s.not_after>now()) and a.authentication_method='web3') then raise exception 'INVALID_WEB3_SESSION'; end if;
select count(*),min(lower(i.identity_data->'custom_claims'->>'address')) into n,addr from auth.identities i where i.user_id=p_user and i.provider='web3' and i.identity_data->'custom_claims'->>'chain'='ethereum' and i.identity_data->'custom_claims'->>'network'='56' and i.identity_data->'custom_claims'->>'domain'='matrix-web3-test.philippebernardin12345.workers.dev' and i.identity_data->'custom_claims'->>'address' ~ '^0x[0-9a-fA-F]{40}$' and lower(i.identity_data->>'sub')='web3:ethereum:'||lower(i.identity_data->'custom_claims'->>'address');
if n<>1 then raise exception 'INVALID_WEB3_IDENTITY'; end if;
return private.create_web3_member(p_user,addr,p_name,p_invitation);
end; $$;
revoke all on function public.matrix_register_verified_test(uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.matrix_register_verified_test(uuid,uuid,text,text) to service_role;
commit;