# POINT FOCAL MATRIX — Solidity financial engine

This folder contains the first isolated Solidity implementation of the approved
POINT FOCAL MATRIX financial rules.

## Scope

- D1 = 0.0018 BNB, represented in wei.
- ×3 progression through N4.
- ×4 progression from N5 through N12.
- N1–N4: 10% levy on G1 + G5, deducted only from G5.
- N5–N11: 10% levy on G1, deducted only from G1; G2–G5 remain reserved for upgrades.
- N12 lifetime status: G1–G5 are personal gains; levy applies only to G1.
- G6 is always reserved for root repositioning.
- Levy split: 90% real sponsor / 10% gas fund.

## Contracts

- `src/PointFocalFinancialEngine.sol`: pure allocation calculation library.
- `src/PointFocalFinancialQuote.sol`: read-only external quote interface for the backend and member app. It has no payable function and cannot transfer BNB.

## Accounting invariant

For every level, the six gross gains must be fully accounted for:

`personal gains + upgrade reserve + sponsor commission + gas fund + root G6 = 6 × level donation`

The test suite checks this invariant for all twelve levels.

## Safety boundary

This increment does not accept or transfer BNB, resolve matrix beneficiaries, verify sponsor identity, execute upgrades, or perform root repositioning. The confirmed routing rule is documented separately; stateful settlement must be integrated with the authoritative on-chain membership and matrix registry, then tested and audited before handling real funds.

The 0.0002 BNB entry bootstrap-gas amount is separate from the 10% levy.

## Run tests

From this directory, with Foundry installed:

```sh
forge test -vv
```
