-- POINT FOCAL MATRIX
-- Cross-platform account association.
-- This migration does NOT modify sponsor_id, root_user_id, member_code,
-- matrix placement, or any existing genealogy record.
--
-- A verified association is accepted only when the POINT FOCAL APP sponsor
-- is already mapped to the exact same MATRIX sponsor. The APP-side sponsor
-- UUID must be supplied by a trusted server-to-server verification flow,
-- never from browser metadata.

create table if not exists public.platform_account_links (
  matrix_user_id uuid primary key
    references public.member_profiles(id) on delete restrict,
  point_focal_user_id uuid not null unique,
  point_focal_sponsor_user_id uuid,
  point_focal_community_link text
    check (
      point_focal_community_link is null
      or point_focal_community_link ~ '^https://pointfocalapp\.com/register\.html\?ref=[A-Z]{4}[0-9]{4}$'
    ),
  link_status text not null default 'pending',
  matrix_ordinary_link_revoked boolean not null default false,
  matrix_km_code uuid not null unique default gen_random_uuid(),
  verified_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint platform_account_links_verified_at_check
    check (
      (link_status = 'pending' and verified_at is null)
      or
      (link_status in ('verified', 'suspended') and verified_at is not null)
    )
);

comment on table public.platform_account_links is
  'One-to-one association between a POINT FOCAL MATRIX member and a POINT FOCAL APP account. Does not alter either platform genealogy.';
comment on column public.platform_account_links.matrix_user_id is
  'Existing MATRIX member_profiles.id. Its sponsor_id and root_user_id are never changed by this association.';
comment on column public.platform_account_links.point_focal_user_id is
  'UUID of the corresponding POINT FOCAL APP account in its separate Supabase project; intentionally has no cross-database foreign key.';
comment on column public.platform_account_links.point_focal_sponsor_user_id is
  'POINT FOCAL APP sponsor UUID, supplied only by trusted server-side verification and checked against the mapped MATRIX sponsor.';
comment on column public.platform_account_links.point_focal_community_link is
  'The member own APP invitation URL, returned only by the authenticated APP backend when its link_active flag is true.';
comment on column public.platform_account_links.link_status is
  'An association can be pending, verified, or suspended. A verified APP link permanently revokes the ordinary MATRIX link.';

create index if not exists platform_account_links_app_sponsor_idx
  on public.platform_account_links (point_focal_sponsor_user_id);

create or replace function private.enforce_platform_account_link_rules()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  matrix_sponsor_id uuid;
begin
  if tg_op = 'INSERT' then
    new.matrix_ordinary_link_revoked := false;
    if new.link_status <> 'pending' or new.verified_at is not null then
      raise exception 'PLATFORM_LINK_MUST_START_PENDING';
    end if;
    return new;
  end if;

  if new.matrix_km_code is distinct from old.matrix_km_code then
    raise exception 'MATRIX_KM_CODE_IS_IMMUTABLE';
  end if;

  if old.link_status in ('verified', 'suspended')
     and (
       new.matrix_user_id is distinct from old.matrix_user_id
       or new.point_focal_user_id is distinct from old.point_focal_user_id
       or new.point_focal_sponsor_user_id is distinct from old.point_focal_sponsor_user_id
     ) then
    raise exception 'VERIFIED_PLATFORM_IDENTITY_MAPPING_IS_IMMUTABLE';
  end if;

  if old.link_status = 'verified'
     and new.link_status not in ('verified', 'suspended') then
    raise exception 'VERIFIED_PLATFORM_LINK_CANNOT_BE_REVERSED';
  end if;

  if old.link_status = 'suspended'
     and new.link_status <> 'suspended' then
    raise exception 'SUSPENDED_PLATFORM_LINK_CANNOT_BE_REACTIVATED_AUTOMATICALLY';
  end if;

  if new.link_status = 'verified' then
    select mp.sponsor_id
      into matrix_sponsor_id
    from public.member_profiles mp
    where mp.id = new.matrix_user_id
    for update;

    if not found then
      raise exception 'MATRIX_MEMBER_NOT_FOUND';
    end if;

    if matrix_sponsor_id is null then
      if new.point_focal_sponsor_user_id is not null then
        raise exception 'PLATFORM_SPONSOR_MISMATCH';
      end if;
    else
      if new.point_focal_sponsor_user_id is null
         or not exists (
           select 1
           from public.platform_account_links sponsor_link
           where sponsor_link.matrix_user_id = matrix_sponsor_id
             and sponsor_link.point_focal_user_id = new.point_focal_sponsor_user_id
             and sponsor_link.link_status = 'verified'
         ) then
        raise exception 'PLATFORM_SPONSOR_MISMATCH';
      end if;
    end if;

    if old.link_status = 'pending' then
      new.verified_at := now();
    end if;
  elsif new.link_status = 'pending' then
    new.verified_at := null;
  elsif new.link_status = 'suspended' then
    new.verified_at := coalesce(old.verified_at, new.verified_at, now());
  end if;

  new.matrix_ordinary_link_revoked :=
    old.matrix_ordinary_link_revoked
    or (new.link_status = 'verified' and new.matrix_ordinary_link_revoked)
    or (new.link_status = 'verified' and new.point_focal_community_link is not null);
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists platform_account_links_rules
  on public.platform_account_links;

create trigger platform_account_links_rules
  before insert or update on public.platform_account_links
  for each row
  execute function private.enforce_platform_account_link_rules();

alter table public.platform_account_links enable row level security;

revoke all on public.platform_account_links from public, anon, authenticated, service_role;
grant select, insert, update on public.platform_account_links to service_role;

revoke all on function private.enforce_platform_account_link_rules()
  from public, anon, authenticated;
grant execute on function private.enforce_platform_account_link_rules()
  to service_role;

-- Disabling the ordinary link is irreversible once a verified APP link exists.
create or replace view public.member_link_access
with (security_invoker = true)
as
select
  mp.id as matrix_user_id,
  coalesce(pal.link_status = 'verified' and pal.point_focal_community_link is not null, false) as point_focal_app_link_active,
  pal.point_focal_community_link,
  case when pal.link_status = 'verified' then pal.matrix_km_code end as matrix_km_code,
  (pal.link_status = 'verified') as matrix_km_link_active,
  not coalesce(pal.matrix_ordinary_link_revoked, false) as matrix_ordinary_link_active,
  coalesce(pal.matrix_ordinary_link_revoked, false) as matrix_ordinary_link_blocked,
  coalesce(pal.link_status, 'matrix_only') as platform_link_status
from public.member_profiles mp
left join public.platform_account_links pal
  on pal.matrix_user_id = mp.id;

comment on view public.member_link_access is
  'Backend-only link policy. A verified dual-platform member has POINT FOCAL APP and MATRIX KM links active and MATRIX ordinary link blocked.';

revoke all on public.member_link_access from public, anon, authenticated;
grant select on public.member_profiles to service_role;
grant select on public.member_link_access to service_role;

CREATE OR REPLACE FUNCTION private.create_member_profile()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  generated_code text;
  resolved_sponsor_id uuid;
  resolved_root_id uuid;
  supplied_sponsor_code text;
  supplied_wallet_address text;
  supplied_km_code text;
  supplied_wallet_network text;
begin
  supplied_wallet_address := trim(coalesce(new.raw_user_meta_data ->> 'wallet_address', ''));
  if supplied_wallet_address !~ '^0x[0-9A-Fa-f]{40}$' then
    raise exception 'INVALID_BEP20_WALLET_ADDRESS';
  end if;

  supplied_wallet_network := coalesce(new.raw_user_meta_data ->> 'wallet_network', 'BEP-20');
  if supplied_wallet_network <> 'BEP-20' then
    raise exception 'INVALID_WALLET_NETWORK';
  end if;

  supplied_sponsor_code := upper(trim(coalesce(new.raw_user_meta_data ->> 'sponsor_code', '')));

  supplied_km_code := lower(trim(coalesce(new.raw_user_meta_data ->> 'matrix_km_code', '')));

  if supplied_km_code <> '' then
    if supplied_sponsor_code <> '' or supplied_km_code !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}
    select p.id, coalesce(p.root_user_id, p.id)
      into resolved_sponsor_id, resolved_root_id
    from public.member_profiles p
    where p.member_code = supplied_sponsor_code
    for update;

    if resolved_sponsor_id is null then
      raise exception 'INVALID_SPONSOR_CODE';
    end if;

    if exists (
      select 1 from public.platform_account_links pal
      where pal.matrix_user_id = resolved_sponsor_id and pal.matrix_ordinary_link_revoked
    ) then
      raise exception 'MATRIX_ORDINARY_LINK_INACTIVE';
    end if;
  else
    select p.id, p.id
      into resolved_sponsor_id, resolved_root_id
    from public.member_profiles p
    where p.id = p.root_user_id
    order by p.created_at
    limit 1;

    if resolved_sponsor_id is null then
      raise exception 'ROOT_ACCOUNT_NOT_CONFIGURED';
    end if;
  end if;

  loop
    generated_code := upper(substr(encode(extensions.gen_random_bytes(5), 'hex'), 1, 8));
    exit when not exists (
      select 1 from public.member_profiles p where p.member_code = generated_code
    );
  end loop;

  insert into public.member_profiles (
    id, member_code, display_name, wallet_address, wallet_network, sponsor_id, root_user_id
  )
  values (
    new.id,
    generated_code,
    nullif(trim(coalesce(new.raw_user_meta_data ->> 'display_name', '')), ''),
    supplied_wallet_address,
    supplied_wallet_network,
    resolved_sponsor_id,
    resolved_root_id
  );

  return new;
end;
$function$
 then
      raise exception 'INVALID_MATRIX_KM_CODE';
    end if;

    select p.id, coalesce(p.root_user_id, p.id)
      into resolved_sponsor_id, resolved_root_id
    from public.platform_account_links pal
    join public.member_profiles p on p.id = pal.matrix_user_id
    where pal.matrix_km_code = supplied_km_code::uuid
      and pal.link_status = 'verified';

    if resolved_sponsor_id is null then
      raise exception 'INVALID_MATRIX_KM_CODE';
    end if;
  elsif supplied_sponsor_code <> '' then
    select p.id, coalesce(p.root_user_id, p.id)
      into resolved_sponsor_id, resolved_root_id
    from public.member_profiles p
    where p.member_code = supplied_sponsor_code;

    if resolved_sponsor_id is null then
      raise exception 'INVALID_SPONSOR_CODE';
    end if;
  else
    select p.id, p.id
      into resolved_sponsor_id, resolved_root_id
    from public.member_profiles p
    where p.id = p.root_user_id
    order by p.created_at
    limit 1;

    if resolved_sponsor_id is null then
      raise exception 'ROOT_ACCOUNT_NOT_CONFIGURED';
    end if;
  end if;

  loop
    generated_code := upper(substr(encode(extensions.gen_random_bytes(5), 'hex'), 1, 8));
    exit when not exists (
      select 1 from public.member_profiles p where p.member_code = generated_code
    );
  end loop;

  insert into public.member_profiles (
    id, member_code, display_name, wallet_address, wallet_network, sponsor_id, root_user_id
  )
  values (
    new.id,
    generated_code,
    nullif(trim(coalesce(new.raw_user_meta_data ->> 'display_name', '')), ''),
    supplied_wallet_address,
    supplied_wallet_network,
    resolved_sponsor_id,
    resolved_root_id
  );

  return new;
end;
$function$;
