# POINT FOCAL MATRIX — Backend API

Backend API for the POINT FOCAL MATRIX member application.

## Stack
- Node.js 20+
- TypeScript
- Express
- Zod environment validation
- Helmet and CORS security middleware

## Local development
```bash
npm install
cp .env.example .env
npm run dev
```

## Build
```bash
npm run typecheck
npm run build
npm start
```

## Initial endpoints
- `GET /` — API identity
- `GET /api/health` — service and configured BNB network status

The health endpoint reports configuration only. It does not claim that a wallet, transaction, smart contract, or blockchain payment has been verified.

## Registration foundation
- Supabase Auth email OTP is the planned authentication flow.
- Member profiles use a unique 8-character member code.
- Structural sponsor genealogy is immutable and separate from matrix placement.
- Confirmed entry rule: 0.002 BNB total (0.0018 BNB N1 + 0.0002 BNB bootstrap gas, entry only).
- See `docs/registration-flow.md` and `database/schema.sql`.

The SQL schema is committed for review; it has **not** been applied to a live Supabase project. The official root account is not yet selected.

## Environment
Configure variables from `.env.example` in the deployment environment. Never commit real RPC credentials, private keys, wallet seed phrases, database passwords, or JWT secrets.

## Render deployment
- Runtime: Node
- Build command: `npm install && npm run build`
- Start command: `npm start`
- Health check path: `/api/health`

## Architecture status
This commit establishes the API and initial member-profile schema only. Matrix placement, FIFO, roll-up, level progression, bonus distribution, withdrawals, payment verification, and smart-contract integration are not implemented. They must be added against the approved POINT FOCAL MATRIX rules and tested before handling real funds.

The frontend must consume this API; it must not calculate or simulate financial balances, bonuses, progression, or blockchain confirmations.
