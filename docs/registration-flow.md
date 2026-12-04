# POINT FOCAL MATRIX — Registration foundation

## Confirmed registration decisions
- Network: BNB Smart Chain (chain ID 56).
- Registration/N1 entry amount: **0.002 BNB**: 0.0018 BNB allocated to N1 and 0.0002 BNB for bootstrap gas, charged only at entry.
- Unique member identifier: 8-character alphanumeric code (generated here as 8 uppercase hexadecimal characters).
- Registration identity: email verified by one-time password (OTP).
- No device/terminal-based account limit.
- Referral links: ordinary member link and KM sponsorship link containing the KM identifier/name.

## Signup sequence
1. Frontend collects email, display name, and optional sponsor code.
2. Supabase Auth sends an email OTP. The frontend must never receive a Supabase service-role key.
3. After OTP verification, Supabase creates the auth user.
4. A database trigger creates the member profile and unique member code.
5. If a sponsor code was provided, it is resolved at creation time; an invalid code rejects profile creation.
6. Structural sponsor_id, root_user_id, and member_code cannot be changed by normal profile updates.

## Root account
The official root account has not yet been selected in this repository. A sponsorless signup therefore receives root_user_id = NULL. After selecting the official root, an administrator must initialize its root_user_id to its own UUID and assign the correct root to existing sponsorless accounts. Do not invent a root identity.

## Important separation
- Structural sponsor genealogy is permanent and distinct from matrix placement or opportunity-level sponsorship.
- This schema does not implement matrix positions, FIFO, roll-up, level progression, bonuses, withdrawals, or payout calculations.
- The 0.002 BNB entry amount is recorded as a confirmed product rule only. No wallet payment is accepted or verified by this schema or the current API.
- Payment verification must later run server-side against BNB Smart Chain and approved contract/token rules. Never trust a transaction hash or payment status supplied by the browser.

## Supabase setup
Review database/schema.sql and apply it only to the dedicated POINT FOCAL MATRIX Supabase project. This SQL has not been executed against a live database.

## Frontend integration contract
- Signup metadata: display_name and optional sponsor_code.
- Authentication: Supabase email OTP.
- Profile lookup: authenticated member reads only their own member_profiles row.
- The member code is returned by the profile row and used to build the ordinary member link. KM link composition is a separate referral presentation rule and must not alter structural sponsorship.
