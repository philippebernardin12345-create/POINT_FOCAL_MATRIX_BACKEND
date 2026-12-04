-- POINT FOCAL MATRIX
-- Initial Supabase/PostgreSQL member-profile schema.
-- This schema stores registration data only. It does not process or verify payments.

create schema if not exists private;
create extension if not exists pgcrypto with schema extensions;

create table if not exists public.member_profiles (
  id uuid primary key references auth.users(id) on delete restrict,
  member_code varchar(8) not null unique,
  display_name text,
  wallet_address text not null
    check (wallet_address ~ '^0x[0-9A-Fa-f]{40}  sponsor_id uuid references public.member_profiles(id) on delete restrict,
  root_user_id uuid references public.member_profiles(id) on delete restrict,
  account_status text not null default 'pending'
    check (account_status in ('pending', 'active', 'suspended')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint member_code_format check (member_code ~ '^[A-F0-9]{8}$')
);

create index if not exists member_profiles_sponsor_id_idx
  on public.member_profiles (sponsor_id);
create index if not exists member_profiles_root_user_id_idx
  on public.member_profiles (root_user_id);

create or replace function private.create_member_profile()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  generated_code text;
  resolved_sponsor_id uuid;
  resolved_root_id uuid;
  supplied_sponsor_code text;
  supplied_wallet_address text;
  supplied_wallet_network text;
begin
  supplied_wallet_address := trim(coalesce(new.raw_user_meta_data ->> 'wallet_address', ''));
  if supplied_wallet_address !~ '^0x[0-9A-Fa-f]{40} := upper(trim(coalesce(new.raw_user_meta_data ->> 'sponsor_code', '')));

  if supplied_sponsor_code <> '' then
    select p.id, coalesce(p.root_user_id, p.id)
      into resolved_sponsor_id, resolved_root_id
    from public.member_profiles p
    where p.member_code = supplied_sponsor_code;

    if resolved_sponsor_id is null then
      raise exception 'INVALID_SPONSOR_CODE';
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
$$;

drop trigger if exists on_auth_user_created_member_profile on auth.users;
create trigger on_auth_user_created_member_profile
  after insert on auth.users
  for each row execute function private.create_member_profile();

create or replace function private.prevent_member_genealogy_change()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.sponsor_id is distinct from old.sponsor_id
     or (old.root_user_id is not null and new.root_user_id is distinct from old.root_user_id)
     or new.member_code is distinct from old.member_code then
    raise exception 'MEMBER_GENEALOGY_AND_CODE_ARE_IMMUTABLE';
  end if;
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists member_profiles_immutable_genealogy on public.member_profiles;
create trigger member_profiles_immutable_genealogy
  before update on public.member_profiles
  for each row execute function private.prevent_member_genealogy_change();

alter table public.member_profiles enable row level security;

drop policy if exists "Members can read their own profile" on public.member_profiles;
create policy "Members can read their own profile"
  on public.member_profiles for select to authenticated
  using ((select auth.uid()) = id);

drop policy if exists "Members can update their own profile" on public.member_profiles;
create policy "Members can update their own profile"
  on public.member_profiles for update to authenticated
  using ((select auth.uid()) = id)
  with check ((select auth.uid()) = id);

revoke all on public.member_profiles from anon, authenticated;
grant select on public.member_profiles to authenticated;
grant update (display_name, wallet_address) on public.member_profiles to authenticated;
revoke all on function private.create_member_profile() from public, anon, authenticated;
revoke all on function private.prevent_member_genealogy_change() from public, anon, authenticated;

-- Root initialization is a deliberate administrative operation after selecting the official root.
-- Do not invent a root identity or apply an initialization statement before that decision.
),
  wallet_network text not null default 'BEP-20'
    check (wallet_network = 'BEP-20'),
  sponsor_id uuid references public.member_profiles(id) on delete restrict,
  root_user_id uuid references public.member_profiles(id) on delete restrict,
  account_status text not null default 'pending'
    check (account_status in ('pending', 'active', 'suspended')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint member_code_format check (member_code ~ '^[A-F0-9]{8}$')
);

create index if not exists member_profiles_sponsor_id_idx
  on public.member_profiles (sponsor_id);
create index if not exists member_profiles_root_user_id_idx
  on public.member_profiles (root_user_id);

create or replace function private.create_member_profile()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  generated_code text;
  resolved_sponsor_id uuid;
  resolved_root_id uuid;
  supplied_sponsor_code text;
  supplied_wallet_address text;
begin
  supplied_wallet_address := trim(coalesce(new.raw_user_meta_data ->> 'wallet_address', ''));
  if supplied_wallet_address !~ '^0x[0-9A-Fa-f]{40}$' then
    raise exception 'INVALID_BEP20_WALLET_ADDRESS';
  end if;

  supplied_sponsor_code := upper(trim(coalesce(new.raw_user_meta_data ->> 'sponsor_code', '')));

  if supplied_sponsor_code <> '' then
    select p.id, coalesce(p.root_user_id, p.id)
      into resolved_sponsor_id, resolved_root_id
    from public.member_profiles p
    where p.member_code = supplied_sponsor_code;

    if resolved_sponsor_id is null then
      raise exception 'INVALID_SPONSOR_CODE';
    end if;
  end if;

  loop
    generated_code := upper(substr(encode(extensions.gen_random_bytes(5), 'hex'), 1, 8));
    exit when not exists (
      select 1 from public.member_profiles p where p.member_code = generated_code
    );
  end loop;

  insert into public.member_profiles (
    id, member_code, display_name, wallet_address, sponsor_id, root_user_id
  )
  values (
    new.id,
    generated_code,
    nullif(trim(coalesce(new.raw_user_meta_data ->> 'display_name', '')), ''),
    supplied_wallet_address,
    resolved_sponsor_id,
    resolved_root_id
  );

  return new;
end;
$$;

drop trigger if exists on_auth_user_created_member_profile on auth.users;
create trigger on_auth_user_created_member_profile
  after insert on auth.users
  for each row execute function private.create_member_profile();

create or replace function private.prevent_member_genealogy_change()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.sponsor_id is distinct from old.sponsor_id
     or (old.root_user_id is not null and new.root_user_id is distinct from old.root_user_id)
     or new.member_code is distinct from old.member_code then
    raise exception 'MEMBER_GENEALOGY_AND_CODE_ARE_IMMUTABLE';
  end if;
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists member_profiles_immutable_genealogy on public.member_profiles;
create trigger member_profiles_immutable_genealogy
  before update on public.member_profiles
  for each row execute function private.prevent_member_genealogy_change();

alter table public.member_profiles enable row level security;

drop policy if exists "Members can read their own profile" on public.member_profiles;
create policy "Members can read their own profile"
  on public.member_profiles for select to authenticated
  using ((select auth.uid()) = id);

drop policy if exists "Members can update their own profile" on public.member_profiles;
create policy "Members can update their own profile"
  on public.member_profiles for update to authenticated
  using ((select auth.uid()) = id)
  with check ((select auth.uid()) = id);

revoke all on public.member_profiles from anon, authenticated;
grant select on public.member_profiles to authenticated;
grant update (display_name, wallet_address) on public.member_profiles to authenticated;
revoke all on function private.create_member_profile() from public, anon, authenticated;
revoke all on function private.prevent_member_genealogy_change() from public, anon, authenticated;

-- Root initialization is a deliberate administrative operation after selecting the official root.
-- Do not invent a root identity or apply an initialization statement before that decision.
 then
    raise exception 'INVALID_BEP20_WALLET_ADDRESS';
  end if;

  supplied_wallet_network := coalesce(new.raw_user_meta_data ->> 'wallet_network', 'BEP-20');
  if supplied_wallet_network <> 'BEP-20' then
    raise exception 'INVALID_WALLET_NETWORK';
  end if;

  supplied_sponsor_code := upper(trim(coalesce(new.raw_user_meta_data ->> 'sponsor_code', '')));

  if supplied_sponsor_code <> '' then
    select p.id, coalesce(p.root_user_id, p.id)
      into resolved_sponsor_id, resolved_root_id
    from public.member_profiles p
    where p.member_code = supplied_sponsor_code;

    if resolved_sponsor_id is null then
      raise exception 'INVALID_SPONSOR_CODE';
    end if;
  end if;

  loop
    generated_code := upper(substr(encode(extensions.gen_random_bytes(5), 'hex'), 1, 8));
    exit when not exists (
      select 1 from public.member_profiles p where p.member_code = generated_code
    );
  end loop;

  insert into public.member_profiles (
    id, member_code, display_name, wallet_address, sponsor_id, root_user_id
  )
  values (
    new.id,
    generated_code,
    nullif(trim(coalesce(new.raw_user_meta_data ->> 'display_name', '')), ''),
    supplied_wallet_address,
    resolved_sponsor_id,
    resolved_root_id
  );

  return new;
end;
$$;

drop trigger if exists on_auth_user_created_member_profile on auth.users;
create trigger on_auth_user_created_member_profile
  after insert on auth.users
  for each row execute function private.create_member_profile();

create or replace function private.prevent_member_genealogy_change()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.sponsor_id is distinct from old.sponsor_id
     or (old.root_user_id is not null and new.root_user_id is distinct from old.root_user_id)
     or new.member_code is distinct from old.member_code then
    raise exception 'MEMBER_GENEALOGY_AND_CODE_ARE_IMMUTABLE';
  end if;
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists member_profiles_immutable_genealogy on public.member_profiles;
create trigger member_profiles_immutable_genealogy
  before update on public.member_profiles
  for each row execute function private.prevent_member_genealogy_change();

alter table public.member_profiles enable row level security;

drop policy if exists "Members can read their own profile" on public.member_profiles;
create policy "Members can read their own profile"
  on public.member_profiles for select to authenticated
  using ((select auth.uid()) = id);

drop policy if exists "Members can update their own profile" on public.member_profiles;
create policy "Members can update their own profile"
  on public.member_profiles for update to authenticated
  using ((select auth.uid()) = id)
  with check ((select auth.uid()) = id);

revoke all on public.member_profiles from anon, authenticated;
grant select on public.member_profiles to authenticated;
grant update (display_name, wallet_address) on public.member_profiles to authenticated;
revoke all on function private.create_member_profile() from public, anon, authenticated;
revoke all on function private.prevent_member_genealogy_change() from public, anon, authenticated;

-- Root initialization is a deliberate administrative operation after selecting the official root.
-- Do not invent a root identity or apply an initialization statement before that decision.
),
  wallet_network text not null default 'BEP-20'
    check (wallet_network = 'BEP-20'),
  sponsor_id uuid references public.member_profiles(id) on delete restrict,
  root_user_id uuid references public.member_profiles(id) on delete restrict,
  account_status text not null default 'pending'
    check (account_status in ('pending', 'active', 'suspended')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint member_code_format check (member_code ~ '^[A-F0-9]{8}$')
);

create index if not exists member_profiles_sponsor_id_idx
  on public.member_profiles (sponsor_id);
create index if not exists member_profiles_root_user_id_idx
  on public.member_profiles (root_user_id);

create or replace function private.create_member_profile()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  generated_code text;
  resolved_sponsor_id uuid;
  resolved_root_id uuid;
  supplied_sponsor_code text;
  supplied_wallet_address text;
begin
  supplied_wallet_address := trim(coalesce(new.raw_user_meta_data ->> 'wallet_address', ''));
  if supplied_wallet_address !~ '^0x[0-9A-Fa-f]{40}$' then
    raise exception 'INVALID_BEP20_WALLET_ADDRESS';
  end if;

  supplied_sponsor_code := upper(trim(coalesce(new.raw_user_meta_data ->> 'sponsor_code', '')));

  if supplied_sponsor_code <> '' then
    select p.id, coalesce(p.root_user_id, p.id)
      into resolved_sponsor_id, resolved_root_id
    from public.member_profiles p
    where p.member_code = supplied_sponsor_code;

    if resolved_sponsor_id is null then
      raise exception 'INVALID_SPONSOR_CODE';
    end if;
  end if;

  loop
    generated_code := upper(substr(encode(extensions.gen_random_bytes(5), 'hex'), 1, 8));
    exit when not exists (
      select 1 from public.member_profiles p where p.member_code = generated_code
    );
  end loop;

  insert into public.member_profiles (
    id, member_code, display_name, wallet_address, sponsor_id, root_user_id
  )
  values (
    new.id,
    generated_code,
    nullif(trim(coalesce(new.raw_user_meta_data ->> 'display_name', '')), ''),
    supplied_wallet_address,
    resolved_sponsor_id,
    resolved_root_id
  );

  return new;
end;
$$;

drop trigger if exists on_auth_user_created_member_profile on auth.users;
create trigger on_auth_user_created_member_profile
  after insert on auth.users
  for each row execute function private.create_member_profile();

create or replace function private.prevent_member_genealogy_change()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.sponsor_id is distinct from old.sponsor_id
     or (old.root_user_id is not null and new.root_user_id is distinct from old.root_user_id)
     or new.member_code is distinct from old.member_code then
    raise exception 'MEMBER_GENEALOGY_AND_CODE_ARE_IMMUTABLE';
  end if;
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists member_profiles_immutable_genealogy on public.member_profiles;
create trigger member_profiles_immutable_genealogy
  before update on public.member_profiles
  for each row execute function private.prevent_member_genealogy_change();

alter table public.member_profiles enable row level security;

drop policy if exists "Members can read their own profile" on public.member_profiles;
create policy "Members can read their own profile"
  on public.member_profiles for select to authenticated
  using ((select auth.uid()) = id);

drop policy if exists "Members can update their own profile" on public.member_profiles;
create policy "Members can update their own profile"
  on public.member_profiles for update to authenticated
  using ((select auth.uid()) = id)
  with check ((select auth.uid()) = id);

revoke all on public.member_profiles from anon, authenticated;
grant select on public.member_profiles to authenticated;
grant update (display_name, wallet_address) on public.member_profiles to authenticated;
revoke all on function private.create_member_profile() from public, anon, authenticated;
revoke all on function private.prevent_member_genealogy_change() from public, anon, authenticated;

-- Root initialization is a deliberate administrative operation after selecting the official root.
-- Do not invent a root identity or apply an initialization statement before that decision.
