\set ON_ERROR_STOP on
create role anon;
create role authenticated;
create schema auth;
create schema private;
create table auth.users(id uuid primary key);
create table public.member_profiles(id uuid primary key references auth.users(id), member_code text unique, root_user_id uuid, account_status text);
insert into auth.users values ('00000000-0000-0000-0000-000000000001'),('00000000-0000-0000-0000-000000000002');
insert into public.member_profiles values ('00000000-0000-0000-0000-000000000001','ABCDEF01','00000000-0000-0000-0000-000000000001','active'),('00000000-0000-0000-0000-000000000002','ABCDEF02','00000000-0000-0000-0000-000000000001','suspended');
\ir ../web3_identity_mapping.draft.sql
\ir ../web3_invitation_validation.draft.sql
do $$
begin
 if (select count(*) from private.member_auth_identities where auth_user_id=member_id and revoked_at is null) <> 2 then raise exception 'mapping failed'; end if;
 if (select count(*) from private.resolve_web3_invitation(' abcdef01 ')) <> 1 then raise exception 'valid invitation failed'; end if;
 if has_function_privilege('authenticated','private.resolve_web3_invitation(text)','EXECUTE') then raise exception 'unexpected execute grant'; end if;
 if has_table_privilege('authenticated','private.member_auth_identities','SELECT') then raise exception 'unexpected table grant'; end if;
 begin
 perform private.resolve_web3_invitation('ABCDEF02');
 raise exception 'suspended accepted';
 exception when raise_exception then if sqlerrm <> 'INVALID_INVITATION' then raise; end if;
 end;
 begin
 perform private.resolve_web3_invitation('');
 raise exception 'empty accepted';
 exception when raise_exception then if sqlerrm <> 'INVALID_INVITATION' then raise; end if;
 end;
 begin
 perform private.resolve_web3_invitation('FFFFFFFF');
 raise exception 'unknown accepted';
 exception when raise_exception then if sqlerrm <> 'INVALID_INVITATION' then raise; end if;
 end;
end $$;

\ir ../web3_member_resolver.draft.sql
do $$
begin
 if private.resolve_active_member('00000000-0000-0000-0000-000000000001') is distinct from '00000000-0000-0000-0000-000000000001'::uuid then raise exception 'active identity failed'; end if;
 update private.member_auth_identities set revoked_at=now() where auth_user_id='00000000-0000-0000-0000-000000000001';
 if private.resolve_active_member('00000000-0000-0000-0000-000000000001') is not null then raise exception 'revoked identity accepted'; end if;
 if private.resolve_active_member('00000000-0000-0000-0000-000000000099') is not null then raise exception 'unknown identity accepted'; end if;
 if has_function_privilege('authenticated','private.resolve_active_member(uuid)','EXECUTE') then raise exception 'unexpected resolver grant'; end if;
end $$;
