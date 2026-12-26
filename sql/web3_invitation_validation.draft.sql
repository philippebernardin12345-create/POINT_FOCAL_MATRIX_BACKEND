-- Staging draft: internal helper only, not exposed as a public RPC.
begin;
create or replace function private.resolve_web3_invitation(invitation text)
returns table(sponsor_id uuid, root_id uuid)
language plpgsql
security invoker
set search_path = ''
as $$
declare normalized text := upper(btrim(coalesce(invitation, '')));
begin
  if normalized !~ '^[A-F0-9]{8}$' then
    raise exception 'INVALID_INVITATION';
  end if;
  return query
    select p.id, coalesce(p.root_user_id, p.id)
    from public.member_profiles p
    where p.member_code = normalized
      and p.account_status <> 'suspended'
    for share;
  if not found then
    raise exception 'INVALID_INVITATION';
  end if;
end;
$$;
revoke all on function private.resolve_web3_invitation(text) from public, anon, authenticated;
commit;
-- Call only inside the trusted atomic registration transaction.
-- Pending sponsors are allowed here; confirm this rule before rollout.
-- No fallback to root for missing invitations.
