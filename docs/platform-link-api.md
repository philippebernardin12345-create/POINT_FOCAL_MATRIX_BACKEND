# POINT FOCAL APP ↔ MATRIX API integration

## Endpoints

- `GET /api/platform-link/access`: requires a MATRIX Supabase access token.
- `POST /api/platform-link/verify`: requires a MATRIX Supabase access token and a POINT FOCAL APP JWT in `pointFocalAccessToken`.

## Trust boundaries

1. MATRIX validates its bearer token with Supabase Auth `getUser(token)`.
2. MATRIX loads the member profile by the authenticated Supabase user ID. Browser-supplied MATRIX IDs are never accepted.
3. MATRIX sends the APP bearer token to POINT FOCAL APP `GET /api/auth/platform-identity`. APP validates its own JWT and returns the authenticated user's ID and sponsor ID.
4. MATRIX never accepts APP user IDs or sponsor IDs from the browser.
5. The database trigger is the final authority for matching the sponsor genealogy when changing the link from pending to verified.

## Required Render environment

- `SUPABASE_URL`: MATRIX Supabase project URL.
- `SUPABASE_ANON_KEY`: MATRIX publishable/anon key, used only to validate member sessions.
- `SUPABASE_SERVICE_ROLE_KEY`: MATRIX service role key; server-side only, never expose to frontend.
- `POINT_FOCAL_API_URL`: POINT FOCAL APP API base URL, including `/api` (for example `https://point-focal.onrender.com/api`).

Do not put the service-role key or either platform's JWT signing secret in the frontend.

## Business rules

- The structural sponsor and root genealogy are never updated.
- A link is verified only if the database trigger confirms the APP sponsor is already mapped to the MATRIX sponsor.
- A suspended association is not reactivated by this endpoint.
- A verified member has the APP community link and MATRIX KM link; the ordinary MATRIX link is disabled.
- A MATRIX-only member without an association retains the ordinary MATRIX link.
- The frontend must obtain the APP token through a real APP login/session; matching email addresses is not proof of identity.

## Deployment status

This API code is prepared in the account-linking pull request. It is not deployed until the pull request is reviewed and merged and the four Render environment variables are configured.
