# POINT FOCAL MATRIX — Solidity financial engine

This folder contains the first isolated Solidity implementation of the approved
financial calculation rules.

## Scope of this first increment

- D1 = 0.0018 BNB, represented in wei.
- ×3 progression through N4.
- ×4 progression from N5 through N12.
- N1–N4: 10% levy on G1 + G5, deducted only from G5.
- N5–N11: 10% levy on G1, deducted only from G1; G2–G5 remain reserved for upgrades.
- N12 lifetime status: G1–G5 are personal gains; only G1 is subject to the 10% levy.
- G6 is always reserved for root repositioning.
- 90% of the levy is assigned to the real sponsor; 10% is assigned to the gas fund.

## Important safety boundary

The current library is a **pure calculation engine**. It does not accept BNB,
send transfers, determine matrix recipients, verify sponsors, process upgrades,
or execute root repositioning. Those stateful payment and matrix modules must
be implemented and audited separately before any real funds are handled.

The 0.0002 BNB entry bootstrap-gas amount is not part of this library and must
remain separate from the 10% levy.

## Run tests

Install Foundry, then from this directory run:

```sh
forge test -vv
```

No deployment or real-payment function is included in this increment.
