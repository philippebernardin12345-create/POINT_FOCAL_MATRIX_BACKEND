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
  if normalized ~ '^[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}
    raise exception 'INVALID_INVITATION';
  end if;
  return query
    select p.id, coalesce(p.root_user_id, p.id)
    from public.member_profiles p
    where p.member_code = normalized
      and p.account_status <> 'suspended'
      and not exists (select 1 from public.platform_account_links pal where pal.matrix_user_id=p.id and (pal.matrix_ordinary_link_revoked or pal.link_status in ('verified','suspended')))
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
 then
    return query select p.id, coalesce(p.root_user_id,p.id)
      from public.platform_account_links pal join public.member_profiles p on p.id=pal.matrix_user_id
      where pal.matrix_km_code=normalized::uuid and pal.link_status='verified' and p.account_status <> 'suspended'
      for share of p, pal;
    if not found then raise exception 'INVALID_INVITATION'; end if;
    return;
  end if;
  if normalized !~ '^[A-F0-9]{8}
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
 then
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
