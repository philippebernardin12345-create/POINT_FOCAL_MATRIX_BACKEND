# POINT FOCAL MATRIX — Registration foundation

## Confirmed registration decisions
- Network: BNB Smart Chain (chain ID 56).
- Registration/N1 entry amount: **0.002 BNB** total: 0.0018 BNB allocated to N1 and 0.0002 BNB reserved for bootstrap gas, charged only once at entry.
- The bootstrap gas allocation is intended to reduce friction for members; it is not a promise that every future transaction will be gas-free.
- Wallet: a BNB Smart Chain-compatible address for receiving USDT BEP-20; exactly 42 characters, starting with `0x` followed by 40 hexadecimal characters.
- Unique member identifier: 8-character uppercase hexadecimal code.
- Registration identity: email verified by one-time password (OTP).
- No device/terminal-based account limit.
- Referral links: ordinary member link and KM sponsorship link containing the KM identifier/name.

## Signup sequence
1. Frontend collects email, display name, required wallet address, and optional sponsor code.
2. Supabase Auth sends an email OTP. The frontend must never receive a Supabase service-role key.
3. After OTP verification, Supabase creates the auth user with `display_name`, `wallet_address`, `wallet_network`, and optional `sponsor_code` metadata.
4. A database trigger validates the wallet address, resolves the optional sponsor, and creates the member profile with a unique member code.
5. An invalid wallet address or invalid sponsor code rejects profile creation.
6. Structural `sponsor_id`, `root_user_id`, and `member_code` cannot be changed by normal profile updates. Members may update their display name and wallet address.

## Root account
The official root account has not yet been selected in this repository. A sponsorless signup therefore receives `root_user_id = NULL`. After selecting the official root, an administrator must initialize its `root_user_id` to its own UUID and assign the correct root to existing sponsorless accounts. Do not invent a root identity.

## Important separation
- Structural sponsor genealogy is permanent and distinct from matrix placement or opportunity-level sponsorship.
- This schema does not implement matrix positions, FIFO, roll-up, level progression, bonuses, withdrawals, or payout calculations.
- The 0.002 BNB entry amount is a confirmed product rule only. No wallet payment is accepted or verified by this schema or the current API.
- Payment verification must later run server-side against BNB Smart Chain and approved contract/token rules. Never trust a transaction hash or payment status supplied by the browser.

## Supabase setup
Review `database/schema.sql` and apply it only to the dedicated POINT FOCAL MATRIX Supabase project. This SQL has not been executed against a live database.

## Frontend integration contract
- Signup metadata: `display_name`, required `wallet_address`, `wallet_network: "BEP-20"`, and optional `sponsor_code`.
- Authentication: Supabase email OTP.
- Profile lookup: authenticated member reads only their own `member_profiles` row.
- The member code is returned by the profile row and used to build the ordinary member link. KM link composition is a separate referral presentation rule and must not alter structural sponsorship.
