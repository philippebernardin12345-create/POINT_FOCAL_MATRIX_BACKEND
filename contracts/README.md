# POINT FOCAL MATRIX — Solidity rules

This folder contains an isolated Hardhat workspace for compiling and testing the Solidity rules library. It does not alter the Express backend's root Node.js package.

## Requirements
- Node.js 20+
- npm

## Install and run
From the repository root:

```bash
cd contracts
npm install
npm test
npm run compile
```

The test harness exposes the library's internal pure functions for automated tests. It is test-only and is not a deployable financial contract.

## Current scope
- D1 progression from N1 to N12
- Initial entry amount
- Two-line capacity formula as currently recorded
- G1–G6 destinations
- Deduction position and 90/9/1 split
- One-time N1 refund recipient by funding mode

## Explicitly not implemented
- Matrix placement and closure
- N2 capacity is fixed at 24 positions: 8 on line 1 + 16 on line 2; no 36-position propagation rule
- Custody or transfer of funds
- FIFO gas-buffer automation or keeper integration
- Registration, eligibility, reactivation, and production payment verification

No deployment or audit is implied by these files. Do not use this code to handle real funds.
