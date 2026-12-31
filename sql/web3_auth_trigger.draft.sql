-- Draft only: confirm actual Supabase provider metadata in isolated project.
-- Keep legacy trigger function intact for rollback.
begin;
create or replace function private.route_member_profile_creation()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
 if new.raw_app_meta_data ->> 'provider' = 'web3' then
   -- No member profile or financial privileges until trusted registration.
   return new;
 end if;
 -- Existing trigger function cannot be invoked as an ordinary function.
 -- Legacy registration continues through its separate conditional trigger.
 return new;
end $$;
revoke all on function private.route_member_profile_creation() from public,anon,authenticated;
-- Replace only after staging verification of provider metadata and all triggers.
drop trigger on_auth_user_created_member_profile on auth.users;
create trigger on_auth_user_created_member_profile after insert on auth.users
for each row when ((new.raw_app_meta_data ->> 'provider') is distinct from 'web3')
execute function private.create_member_profile();
create trigger on_auth_web3_user_created after insert on auth.users
for each row when ((new.raw_app_meta_data ->> 'provider') = 'web3')
execute function private.route_member_profile_creation();
commit;
