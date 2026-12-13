create schema if not exists private;
create table private.point_focal_launch_leaders (
  point_focal_user_id uuid primary key
);
alter table private.point_focal_launch_leaders enable row level security;
revoke all on private.point_focal_launch_leaders from public, anon, authenticated;

create table private.point_focal_account_links (
  matrix_member_id uuid primary key references public.member_profiles(id) on delete restrict,
  point_focal_user_id uuid not null unique,
  linked_at timestamptz not null default now()
);
alter table private.point_focal_account_links enable row level security;
revoke all on private.point_focal_account_links from public, anon, authenticated;

create function public.get_my_point_focal_link_status()
returns table (is_linked boolean, is_launch_leader boolean)
language sql stable security definer set search_path = ''
as $$
  select p.point_focal_user_id is not null, l.point_focal_user_id is not null
  from (select auth.uid() as member_id) caller
  left join private.point_focal_account_links p on p.matrix_member_id = caller.member_id
  left join private.point_focal_launch_leaders l on l.point_focal_user_id = p.point_focal_user_id;
$$;
revoke all on function public.get_my_point_focal_link_status() from public, anon, authenticated;
grant execute on function public.get_my_point_focal_link_status() to authenticated;
