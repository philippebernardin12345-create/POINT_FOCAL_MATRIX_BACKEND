// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "../libraries/PointFocalMatrixPositions.sol";

/// @dev Test adapter for trusted settlement calls. Deploy only in tests.
contract PointFocalMatrixPositionsHarness {
    using PointFocalMatrixPositions for PointFocalMatrixPositions.Ledger;

    PointFocalMatrixPositions.Ledger private ledger;

    function initializeRoot(bytes32 memberId) external {
        ledger.initializeRoot(memberId);
    }

    function settlePlaced(
        uint256 positionId, uint8 level, PointFocalMatrixRules.GainPosition gain, uint256 payingPositionId
    ) external {
        ledger.recordPlacedGain(positionId, level, gain, payingPositionId);
    }

    function openEntry(bytes32 memberId) external {
        ledger.openEntry(memberId);
    }

    function openInvitedEntry(bytes32 memberId, uint256 sponsorPositionId) external {
        ledger.openInvitedEntry(memberId, sponsorPositionId);
    }

    function realSponsor(uint256 positionId) external view returns (bytes32) {
        return ledger.positions[positionId].realSponsorId;
    }

    function advance(uint256 positionId) external {
        ledger.advance(positionId);
    }

    function settle(uint256 positionId, uint8 level, PointFocalMatrixRules.GainPosition gain) external {
        ledger.recordSettledGain(positionId, level, gain);
    }

    function fundBonus(bytes32 memberId, uint8 level, bool prelaunchLeader) external {
        ledger.recordFundedLeaderBonus(memberId, level, prelaunchLeader);
    }

    function openMatrix(uint8 level, uint256 positionId) external {
        ledger.openMatrix(level, positionId);
    }

    function placeWaiting(uint8 level, uint256 limit) external returns (uint256) {
        return ledger.placeWaitingPositions(level, limit);
    }

    function placement(uint8 level, uint256 positionId)
        external
        view
        returns (PointFocalMatrixPlacement.Slot memory)
    {
        return ledger.placement.queues[level].placements[positionId];
    }

    function position(uint256 id)
        external
        view
        returns (bytes32 memberId, uint256 sourceId, uint8 level, uint8 origin, bool closed)
    {
        PointFocalMatrixPositions.Position storage item = ledger.positions[id];
        return (item.memberId, item.sourcePositionId, item.highestLevel, uint8(item.origin), item.closed);
    }

    function counts(bytes32 memberId) external view returns (uint256 total, uint256 active) {
        return (ledger.lastPositionId, ledger.activeCount[memberId]);
    }
}
