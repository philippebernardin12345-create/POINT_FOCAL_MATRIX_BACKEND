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

    function withdraw() external {
        treasury.withdraw(payable(msg.sender));
    }
}
