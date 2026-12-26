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

\ir ../web3_wallet_registry.draft.sql
do $$
declare a uuid := '00000000-0000-0000-0000-000000000001'; b uuid := '00000000-0000-0000-0000-000000000002';
begin
 update private.member_auth_identities set revoked_at=null where auth_user_id=a;
 insert into private.member_verified_wallets(wallet_address,member_id,auth_user_id,purpose) values ('0x'||repeat('a',40),a,a,'primary'),('0x'||repeat('b',40),a,a,'backup');
 begin
 insert into private.member_verified_wallets(wallet_address,member_id,auth_user_id,purpose) values ('0x'||repeat('c',40),a,a,'primary');
 raise exception 'second primary accepted';
 exception when unique_violation then null;
 end;
 begin
 insert into private.member_verified_wallets(wallet_address,member_id,auth_user_id,purpose) values ('0x'||repeat('a',40),b,b,'primary');
 raise exception 'duplicate address accepted';
 exception when unique_violation then null;
 end;
 begin
 insert into private.member_verified_wallets(wallet_address,member_id,auth_user_id,purpose) values ('0x'||repeat('d',40),b,a,'primary');
 raise exception 'cross member identity accepted';
 exception when foreign_key_violation then null;
 end;
 if has_table_privilege('authenticated','private.member_verified_wallets','INSERT') then raise exception 'unexpected wallet grant'; end if;
end $$;

\ir ../web3_verified_wallet_resolver.draft.sql
do $$
declare a uuid := '00000000-0000-0000-0000-000000000001'; b uuid := '00000000-0000-0000-0000-000000000002'; addr text := '0x'||repeat('a',40);
begin
 if private.resolve_verified_primary_wallet(a,addr) is distinct from a then raise exception 'primary resolution failed'; end if;
 if private.resolve_verified_primary_wallet(b,addr) is not null then raise exception 'foreign identity accepted'; end if;
 if private.resolve_verified_primary_wallet(a,'0x'||repeat('b',40)) is not null then raise exception 'backup accepted as primary'; end if;
 if private.resolve_verified_primary_wallet(a,'0x'||repeat('f',40)) is not null then raise exception 'unknown address accepted'; end if;
 update private.member_auth_identities set revoked_at=now() where auth_user_id=a;
 if private.resolve_verified_primary_wallet(a,addr) is not null then raise exception 'revoked identity accepted'; end if;
 update private.member_auth_identities set revoked_at=null where auth_user_id=a;
 update private.member_verified_wallets set revoked_at=now() where wallet_address=addr;
 if private.resolve_verified_primary_wallet(a,addr) is not null then raise exception 'revoked wallet accepted'; end if;
 if has_function_privilege('authenticated','private.resolve_verified_primary_wallet(uuid,text)','EXECUTE') then raise exception 'unexpected resolver grant'; end if;
end $$;

alter table public.member_profiles add column display_name text, add column wallet_address text, add column wallet_network text, add column sponsor_id uuid;
\ir ../web3_create_member.draft.sql
insert into auth.users values ('00000000-0000-0000-0000-000000000003'),('00000000-0000-0000-0000-000000000004');
do $$
declare c uuid := '00000000-0000-0000-0000-000000000003'; d uuid := '00000000-0000-0000-0000-000000000004'; addr text := '0x'||repeat('e',40);
begin
 if private.create_web3_member(c,addr,'Test member','ABCDEF01') is distinct from c then raise exception 'creation failed'; end if;
 if not exists(select 1 from public.member_profiles where id=c and account_status='pending' and sponsor_id='00000000-0000-0000-0000-000000000001') then raise exception 'profile incorrect'; end if;
 if private.resolve_verified_primary_wallet(c,addr) is distinct from c then raise exception 'wallet mapping missing'; end if;
 begin
 perform private.create_web3_member(d,addr,'Duplicate','ABCDEF01');
 raise exception 'duplicate wallet accepted';
 exception when unique_violation then null;
 end;
 if exists(select 1 from public.member_profiles where id=d) or exists(select 1 from private.member_auth_identities where auth_user_id=d) then raise exception 'partial registration persisted'; end if;
 if has_function_privilege('authenticated','private.create_web3_member(uuid,text,text,text)','EXECUTE') then raise exception 'unexpected registration grant'; end if;
end $$;

alter table auth.users add column raw_app_meta_data jsonb;
create table private.legacy_trigger_calls(id uuid primary key);
create function private.create_member_profile() returns trigger language plpgsql as $$
begin insert into private.legacy_trigger_calls values(new.id); return new; end $$;
create trigger on_auth_user_created_member_profile after insert on auth.users for each row execute function private.create_member_profile();
\ir ../web3_auth_trigger.draft.sql
insert into auth.users(id,raw_app_meta_data) values
('00000000-0000-0000-0000-000000000005','{"provider":"web3"}'),
('00000000-0000-0000-0000-000000000006','{"provider":"email"}'),
('00000000-0000-0000-0000-000000000007',null);
do $$
begin
 if exists(select 1 from private.legacy_trigger_calls where id='00000000-0000-0000-0000-000000000005') then raise exception 'Web3 incorrectly routed to legacy'; end if;
 if (select count(*) from private.legacy_trigger_calls) <> 2 then raise exception 'legacy routing failed'; end if;
 if exists(select 1 from public.member_profiles where id='00000000-0000-0000-0000-000000000005') then raise exception 'premature profile'; end if;
end $$;
