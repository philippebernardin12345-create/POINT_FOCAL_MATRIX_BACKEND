# POINT FOCAL MATRIX — Backend Phase 1 Audit

Date: 2026-12-05

## Scope

This document records the read-only baseline for Phase 1. It does not implement financial logic, accept payments, change Supabase data, or deploy a smart contract.

## Confirmed live baseline

Supabase project: `akenayvgobtwllbhgodo`

The live `public` schema currently exposes one application table:

### `public.member_profiles`

Columns observed:
- `id uuid` — primary key and foreign key to `auth.users(id)`
- `member_code varchar(8)` — unique, uppercase hexadecimal format
- `display_name text`
- `sponsor_id uuid` — self-reference to `member_profiles(id)`
- `root_user_id uuid` — self-reference to `member_profiles(id)`
- `account_status text` — constrained to `pending`, `active`, `suspended`
- `created_at timestamptz`
- `updated_at timestamptz`
- `wallet_address text`
- `wallet_network text` — constrained to `BEP-20`

RLS is enabled. Foreign keys exist for the Auth user, sponsor, and root.

### Existing test members

- Eldamama: member code `6D5F1E4E`; no sponsor; root points to itself; status `pending`.
- Gabriel4: member code `DBD9FB31`; sponsor points to Eldamama; root points to Eldamama; status `pending`.

Both member profiles were matched to their corresponding `auth.users` rows. Both email confirmations and sign-ins were observed.

## Confirmed product decisions

- Blockchain target: BNB Smart Chain mainnet, chain ID `56`.
- Network label for member wallets: `BEP-20`.
- Entry/N1 amount recorded in the backend project notes: `0.002 BNB` total, composed of `0.0018 BNB` for N1 and a one-time `0.0002 BNB` bootstrap-gas allocation at entry.
- No extra bootstrap-gas charge is specified for later levels.
- Email authentication uses Supabase Auth email OTP.
- Member code is a unique 8-character uppercase hexadecimal identifier.
- Structural sponsor genealogy is separate from matrix placement and must not be silently rewritten by placement logic.
- The frontend must not calculate or simulate financial balances, bonuses, progression, or blockchain confirmations.
- No payment verification, matrix engine, FIFO, roll-up, bonus distribution, withdrawals, or contract integration is currently implemented in this backend scaffold.

## Rules that must remain inactive until approved and implemented

The following are not to be inferred from unrelated/legacy projects or coded from assumptions:
- Exact N1–N12 level amounts and progression multipliers beyond the confirmed entry amount above.
- Matrix width, placement order, and placement-sponsor rules.
- Referral-count thresholds and eligibility transitions.
- FIFO, roll-up, reassignment, and inactivity handling.
- Bonus routing, fee allocation, withdrawals, and gas-reserve policy.
- Any payment-verification or smart-contract event lifecycle.

These rules must be recorded in a versioned business-rules specification before financial backend implementation.

## Immediate backend Phase 1 work

1. Preserve the working signup/Auth/profile flow and the two existing member records.
2. Audit the current backend source, environment validation, API routes, and live Supabase schema.
3. Document the separation between permanent sponsor genealogy and future matrix placement.
4. Define a non-financial member/status API contract.
5. Add financial and matrix modules only after the corresponding business rules are explicitly approved.
6. Keep all blockchain/payment functions disabled until a tested contract exists.

## Important discrepancy to resolve

The backend README currently says the schema has not been applied and the official root account has not been selected. The live Supabase database now contains two profiles, with Eldamama acting as the current root for this test genealogy. The README and setup notes must be reconciled with the actual deployed database before any migration or root-initialization operation.

## Safety boundary

This audit is documentation only. No Supabase migration, SQL write, payment, wallet transaction, or contract deployment was performed.
