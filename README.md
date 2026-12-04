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

## Environment
Configure variables from `.env.example` in the deployment environment. Never commit real RPC credentials, private keys, wallet seed phrases, database passwords, or JWT secrets.

## Render deployment
- Runtime: Node
- Build command: `npm install && npm run build`
- Start command: `npm start`
- Health check path: `/api/health`

## Architecture status
This commit establishes the API foundation only. Authentication, persistence, referral genealogy, matrix placement, level rules, payment verification, bonuses, withdrawals, and smart-contract integration are intentionally not implemented yet. They must be added against the approved POINT FOCAL MATRIX business rules and tested before handling real funds.

The frontend must consume this API; it must not calculate or simulate financial balances, bonuses, progression, or blockchain confirmations.
