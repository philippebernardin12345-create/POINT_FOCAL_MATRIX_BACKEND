# POINT FOCAL MATRIX — Upgrade routing rule (V1)

## Confirmed rule

The upgrade-reserve gains are routed to the **grandparent sponsor** (the sponsor of the beneficiary's real sponsor) of the member who is the beneficiary of the corresponding gain:

- N1–N3: G2, G3 and G4.
- N4–N11: G2, G3, G4 and G5.
- N12: no upgrade reserve; G2–G5 are personal gains.
- G6 remains reserved for root repositioning at every level.
- The separate 10% levy is split 90% to the beneficiary's real sponsor and 10% to the gas fund.

## Required recipient resolution

The financial calculation library deliberately does not decide addresses. Before any BNB settlement is implemented, a stateful settlement module must resolve and validate, for each upgrade gain:

1. The member who occupies the corresponding G position in the matrix (the actual position beneficiary).
2. The position beneficiary's immutable real sponsor.
3. The real sponsor's own sponsor (the grandparent recipient).
4. The destination address for the upgrade amount.

The resolver must use the canonical on-chain membership/sponsorship registry. A caller-supplied address must never be accepted as proof of a sponsor relationship. Missing or invalid ancestry must revert the complete settlement; funds must not silently be redirected to an arbitrary wallet.

## Accounting and settlement constraints

- G2–G4 (and G5 from N4 to N11) remain upgrade-designated amounts; they are not personal withdrawals.
- N12 has no upgrade-designated amounts.
- Levy source by level: N1–N3, 10% of G1 + G5 deducted only from G5; N4–N11, 10% of one donation deducted only from G1; N12, 10% of G1–G5 deducted only from G1. In both periods, 90% of the levy goes to the beneficiary's immutable real sponsor and 10% to the gas fund. The real-sponsor levy commission is separate from the grandparent upgrade routing.
- G6 is separate from both and is handled by the root repositioning mechanism.
- The 0.0002 BNB bootstrap-gas amount is separate from the levy and from these six gains.
- Every settlement must be atomic, protected against reentrancy and replay, and emit an event identifying the payment, level, gain slot, beneficiary, and resolved recipient.
- Do not enable real BNB transfers until the membership registry, matrix-position beneficiary mapping, and root-resolution rules are integrated and tested on BSC Testnet.

## Open integration dependency

The existing financial quote contract is read-only. This document records the approved routing rule but does not implement or authorize transfers. The production settlement contract must be connected to the authoritative member and matrix registry before it can safely calculate recipient addresses.
