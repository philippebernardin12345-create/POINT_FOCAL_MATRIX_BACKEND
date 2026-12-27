# POINT FOCAL APP ↔ POINT FOCAL MATRIX account association

## Product rule

A person who has accounts on both platforms keeps exactly two active personal links:

- POINT FOCAL APP: global community invitation link.
- POINT FOCAL MATRIX KM: KM sponsorship and entry-funding link.

The ordinary MATRIX link is blocked for that person. A person who is only on MATRIX keeps the ordinary MATRIX link until a dual-platform association is initiated.

## Genealogy invariant

This association is not a sponsorship transfer and never edits either platform's sponsor tree.

- MATRIX `member_profiles.sponsor_id` is unchanged.
- MATRIX `member_profiles.root_user_id` is unchanged.
- POINT FOCAL APP `users.sponsor_id` is unchanged.
- A dual-platform association is verified only if the APP sponsor UUID maps to the exact MATRIX sponsor UUID through an already verified account association.
- Root/sponsorless accounts must be sponsorless on both sides.

The sponsor's account association must therefore be verified before a sponsored member's association can become verified.

## Database migration

`supabase/migrations/20261205160000_platform_account_linking.sql` adds:

- `public.platform_account_links`: one-to-one mapping from MATRIX user UUID to POINT FOCAL APP user UUID.
- A server-side trigger that freezes verified identity mappings and checks that both platforms have the same sponsor.
- `public.member_link_access`: backend-only view describing which of the three links may be used.

No existing member, sponsor, root, placement, payment, or genealogy row is updated or backfilled.

## Required server workflow

1. The member authenticates separately on both platforms.
2. The backend verifies both sessions against their respective Supabase projects. Matching email addresses alone are not proof of account ownership.
3. The backend obtains the APP account UUID and its actual `users.sponsor_id` from a trusted server-side APP lookup. Never accept these identifiers from browser metadata.
4. The backend creates a `pending` row in `platform_account_links`. While pending, the ordinary MATRIX link is blocked.
5. The backend verifies the sponsor mapping. The sponsor must already have a verified association unless both sponsor IDs are null (root/sponsorless account).
6. The backend changes the association to `verified`. The database trigger checks the sponsor match and records `verified_at`.
7. The backend reads `member_link_access` and applies the policy on every link-generation and referral-registration request.

## Link policy

| Association state | POINT FOCAL APP | MATRIX KM | MATRIX ordinary |
| --- | --- | --- | --- |
| No association | Not linked | Not linked | Allowed for MATRIX-only member |
| Pending | Not active yet | Not active yet | Blocked |
| Verified | Active | Active | Blocked |
| Suspended | Blocked | Blocked | Blocked |

A suspended association does not automatically restore the ordinary MATRIX link. This avoids accidentally creating a third link after a dual-platform identity has been established.

## Security and deployment

- The association table has RLS enabled and grants no access to `anon` or `authenticated`.
- Only the backend `service_role` may read or write the association table and policy view. Its key must never reach the frontend.
- The migration is additive and intentionally does not alter genealogy.
- The migration file is prepared in a feature branch. It has not been applied to the live Supabase database.
- The backend must implement the trusted cross-project session verification and use `member_link_access` before the feature is enabled for members.
