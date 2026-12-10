// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "../libraries/PointFocalMatrixTreasury.sol";

/// @dev Test adapter. Settlement recipients are untrusted input here; never deploy for live funds.
contract PointFocalMatrixTreasuryHarness {
    using PointFocalMatrixPositions for PointFocalMatrixPositions.Ledger;
    using PointFocalMatrixTreasury for PointFocalMatrixTreasury.State;

    PointFocalMatrixPositions.Ledger private ledger;
    PointFocalMatrixTreasury.State private treasury;

    constructor(bytes32 memberId) {
        ledger.initializeRoot(memberId);
    }

    function enter(bytes32 memberId) external payable {
        uint256 positionId = ledger.openEntry(memberId);
        treasury.fundEntry(positionId, msg.value);
        ledger.placeWaitingPositions(1, 1);
    }

    function settle(
        PointFocalMatrixRules.GainPosition gain,
        uint256 payingPositionId,
        PointFocalMatrixSettlement.Recipients calldata recipients
    ) external {
        treasury.settle(ledger, 1, 1, gain, payingPositionId, recipients);
    }

    function balances(uint256 positionId, address recipient)
        external view returns (uint256 donationCredit, uint256 gasReserve, uint256 withdrawable)
    {
        return (treasury.donationCredit[positionId][1], treasury.gasReserve, treasury.withdrawable[recipient]);
    }

    function progression() external view returns (uint8 level, uint256 upgradeReserve, uint256 n2Credit) {
        return (ledger.positions[1].highestLevel, treasury.upgradeReserve[1], treasury.donationCredit[1][2]);
    }

    function fixtureLevelTwo(bytes32 memberId) external payable {
        ledger.advance(1);
        ledger.openMatrix(2, 1);
        // The N2 test seeds the root matrix explicitly, without an entrant in its own matrix.
        ledger.waiting[2].head++;
        uint256 positionId = ledger.openEntry(memberId);
        ledger.advance(positionId);
        treasury.donationCredit[positionId][2] = msg.value;
        ledger.placeWaitingPositions(2, 1);
    }

    function settleFirstN2(
        uint256 payerId, PointFocalMatrixSettlement.Recipients calldata recipients
    ) external {
        treasury.settle(ledger, 1, 2, PointFocalMatrixRules.GainPosition.G1, payerId, recipients);
    }

    function fixtureLeaderLevelFive() external {
        for (uint8 level = 2; level <= 5; level++) ledger.advance(1);
    }

    function depositGas() external payable {
        treasury.gasSurplus += msg.value;
    }

    function claimBonus(bytes32 memberId) external {
        treasury.fundLeaderBonus(ledger, memberId, 5, true);
    }

    function placeN1(uint256 count) external {
        ledger.placeWaitingPositions(1, count);
    }

    function gasSurplus() external view returns (uint256) {
        return treasury.gasSurplus;
    }

    function settleBonusG1(
        uint256 positionId, uint256 payerId, PointFocalMatrixSettlement.Recipients calldata recipients
    ) external {
        treasury.settle(ledger, positionId, 1, PointFocalMatrixRules.GainPosition.G1, payerId, recipients);
    }

    function withdraw() external {
        treasury.withdraw(payable(msg.sender));
    }
}
