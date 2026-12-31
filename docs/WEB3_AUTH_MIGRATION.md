# Migration Web3 — Matrix Point Focal

Status: design and staging only. Do not apply to production yet.

## Observed production schema
- auth.users AFTER INSERT invokes private.create_member_profile().
- The trigger expects wallet_address in raw_user_meta_data and currently allows a missing sponsor code.
- public.member_profiles.id references auth.users(id) ON DELETE RESTRICT.
- SELECT and UPDATE RLS currently compare auth.uid() with member_profiles.id.
- Member codes are unique, eight uppercase hexadecimal characters.
- Wallet network is constrained to BEP-20.

## Required migration
1. Preserve all existing member UUIDs, sponsor/root references, and protected leader accounts.
2. Introduce a private authentication-to-member mapping with unique auth user identifiers and explicit revocation. Backfill existing mappings without treating manually supplied wallet addresses as verified.
3. Adapt the auth creation trigger so Web3 users can authenticate without automatically becoming Matrix members. Keep unregistered sessions outside member APIs and RLS.
4. Complete registration in a server-authorized atomic operation: validate trusted Web3 identity, verified wallet, invitation, rate limits and CAPTCHA; enforce uniqueness and reject missing/invalid invitation. Never authorize from user-editable metadata.
5. Update all RLS and backend ownership checks to resolve the permanent member UUID. Restrict direct changes to wallet, sponsor, root, account status and identity mappings.
6. Existing members must prove control of their existing account and new wallet before linking; no automatic merge by address alone.
7. Design backup wallet and revocation/recovery before disabling legacy login. Preserve administrator access.
8. Keep production provider and frontend unchanged until staging tests pass.

## Acceptance tests
- Valid BSC wallet signature and valid invitation create exactly one pending member.
- Missing/invalid invitation, replayed signature, duplicate wallet and invalid network fail safely.
- An authenticated user without a member mapping cannot access member data.
- Users cannot read or change another member, sponsor, root or payout address.
- Existing member UUIDs and genealogy survive linking and wallet rotation.
- SafePal Android DApp browser and WalletConnect compatibility tested separately.
- Verify actual Supabase identity fields and provider behavior before implementing SQL.
- Build frontend/backend and run regression tests before rollout.
