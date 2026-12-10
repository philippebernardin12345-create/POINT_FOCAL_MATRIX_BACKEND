// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "./PointFocalMatrixRules.sol";
import "./PointFocalMatrixPlacement.sol";

/// @notice Position accounting shared by the settlement engine.
/// @dev The calling contract authenticates members and settles funds in the same
/// transaction as these calls. This library tracks positions and their placement.
library PointFocalMatrixPositions {
    using PointFocalMatrixPlacement for PointFocalMatrixPlacement.State;

    uint8 private constant ALL_GAINS = 0x3f;

    enum Origin {
        Entry,
        Purchase,
        Reposition,
        LeaderBonus,
        Root
    }

    struct Position {
        bytes32 memberId;
        bytes32 realSponsorId;
        uint256 sponsorPositionId;
        uint256 sourcePositionId;
        uint8 highestLevel;
        uint8 completedLevels;
        Origin origin;
        bool closed;
        mapping(uint8 => uint8) settledGains;
    }

    struct PendingPlacements {
        uint256 head;
        uint256[] positionIds;
    }

    struct Ledger {
        uint256 lastPositionId;
        PointFocalMatrixPlacement.State placement;
        mapping(uint8 => PendingPlacements) waiting;
        mapping(uint256 => Position) positions;
        mapping(bytes32 => uint256) activeCount;
        mapping(bytes32 => uint16) reachedLevels;
        mapping(bytes32 => uint16) grantedBonuses;
    }

    error InvalidMember();
    error UnknownPosition();
    error PositionClosed();
    error LevelNotReached();
    error FinalLevelReached();
    error GainAlreadySettled();
    error BonusUnavailable();
    error RootAlreadyInitialized();
    error InvalidGainPayer();

    event PositionOpened(
        uint256 indexed positionId,
        bytes32 indexed memberId,
        Origin origin,
        uint256 indexed sourcePositionId
    );
    event PositionClosedAtN12(uint256 indexed positionId);
    event PositionQueued(uint8 indexed level, uint256 indexed positionId);

    /// @notice Open the first N1 matrix for the configured root, without claiming a slot.
    function initializeRoot(Ledger storage ledger, bytes32 memberId) internal returns (uint256 positionId) {
        if (memberId == bytes32(0)) revert InvalidMember();
        if (ledger.lastPositionId != 0) revert RootAlreadyInitialized();
        positionId = _open(ledger, memberId, Origin.Root, 0);
        ledger.placement.registerMatrix(1, positionId);
    }

    function openEntry(Ledger storage ledger, bytes32 memberId) internal returns (uint256) {
        if (memberId == bytes32(0)) revert InvalidMember();
        return _open(ledger, memberId, Origin.Entry, 0);
    }

    /// @notice Register an invited entry and retain its real sponsor across spillover.
    function openInvitedEntry(Ledger storage ledger, bytes32 memberId, uint256 sponsorPositionId)
        internal
        returns (uint256 positionId)
    {
        if (memberId == bytes32(0)) revert InvalidMember();
        Position storage sponsor = _activePosition(ledger, sponsorPositionId);
        positionId = _open(ledger, memberId, Origin.Entry, 0);
        Position storage position = ledger.positions[positionId];
        position.realSponsorId = sponsor.memberId;
        position.sponsorPositionId = sponsorPositionId;
    }

    /// @notice Called when the upgrade to the next level has been funded.
    function advance(Ledger storage ledger, uint256 positionId) internal {
        Position storage position = _activePosition(ledger, positionId);
        if (position.highestLevel == PointFocalMatrixRules.MAX_LEVEL) revert FinalLevelReached();

        position.highestLevel++;
        ledger.reachedLevels[position.memberId] |= _levelBit(position.highestLevel);
        _enqueue(ledger, position.highestLevel, positionId);
    }

    /// @notice Mark an active position's matrix as open to receive placements.
    /// @dev The calling contract decides when its matrix opens.
    function openMatrix(Ledger storage ledger, uint8 level, uint256 positionId) internal {
        Position storage position = _activePosition(ledger, positionId);
        if (level == 0 || level > position.highestLevel) revert LevelNotReached();
        ledger.placement.registerMatrix(level, positionId);
    }

    /// @notice Assign waiting positions in arrival order, with bounded work per call.
    function placeWaitingPositions(Ledger storage ledger, uint8 level, uint256 limit)
        internal
        returns (uint256 placed)
    {
        PointFocalMatrixRules.matrixLineCapacities(level);
        PendingPlacements storage waiting = ledger.waiting[level];
        PointFocalMatrixPlacement.LevelQueue storage destinations = ledger.placement.queues[level];

        while (
            placed < limit && waiting.head < waiting.positionIds.length
                && destinations.head < destinations.matrices.length
        ) {
            uint256 positionId = waiting.positionIds[waiting.head];
            uint256 sponsorPositionId = ledger.positions[positionId].sponsorPositionId;
            if (level == 1 && sponsorPositionId != 0) {
                if (!ledger.placement.placeInvite(positionId, sponsorPositionId)) break;
            } else {
                ledger.placement.place(level, positionId);
            }
            if (level == 1 && !destinations.registered[positionId]) {
                ledger.placement.registerMatrix(level, positionId);
            }
            waiting.head++;
            placed++;
        }
    }

    /// @notice Check the paying position against the placement that triggered this gain.
    /// @dev The calling contract must settle the donation atomically with this record.
    function recordPlacedGain(
        Ledger storage ledger,
        uint256 positionId,
        uint8 level,
        PointFocalMatrixRules.GainPosition gain,
        uint256 payingPositionId
    ) internal {
        if (
            payingPositionId == 0
                || ledger.placement.queues[level].gainPayers[positionId][uint8(gain)] != payingPositionId
        ) revert InvalidGainPayer();
        recordSettledGain(ledger, positionId, level, gain);
    }

    /// @notice Record a gain after its distribution and any required root payment.
    /// @dev G1 and G6 are recorded atomically with the opening of their new positions.
    /// Earlier levels may still have outstanding gains after an upgrade.
    function recordSettledGain(
        Ledger storage ledger,
        uint256 positionId,
        uint8 level,
        PointFocalMatrixRules.GainPosition gain
    ) internal {
        Position storage position = _activePosition(ledger, positionId);
        if (level == 0 || level > position.highestLevel) revert LevelNotReached();

        uint8 bit = uint8(1) << uint8(gain);
        uint8 previous = position.settledGains[level];
        if ((previous & bit) != 0) revert GainAlreadySettled();

        uint8 settled = previous | bit;
        position.settledGains[level] = settled;

        if (gain == PointFocalMatrixRules.GainPosition.G1) {
            (uint8 count,) = PointFocalMatrixRules.automaticPurchase(level);
            for (uint8 index = 0; index < count; index++) {
                _open(ledger, position.memberId, Origin.Purchase, positionId);
            }
        }

        if (PointFocalMatrixRules.gainDestination(level, gain) == PointFocalMatrixRules.GainDestination.ROOT) {
            _open(ledger, position.memberId, Origin.Reposition, positionId);
        }

        if (settled == ALL_GAINS) {
            position.completedLevels++;
            if (position.completedLevels == PointFocalMatrixRules.MAX_LEVEL) {
                position.closed = true;
                ledger.activeCount[position.memberId]--;
                emit PositionClosedAtN12(positionId);
            }
        }
    }

    /// @notice Register a bonus after debiting its full cost from the gas surplus.
    /// @dev The caller verifies the original leader roster and debits the funds atomically.
    function recordFundedLeaderBonus(
        Ledger storage ledger,
        bytes32 memberId,
        uint8 level,
        bool prelaunchLeader
    ) internal {
        if (level == 0 || level > PointFocalMatrixRules.MAX_LEVEL) revert LevelNotReached();
        uint16 bit = _levelBit(level);
        if ((ledger.reachedLevels[memberId] & bit) == 0) revert LevelNotReached();

        bool alreadyGranted = (ledger.grantedBonuses[memberId] & bit) != 0;
        (uint8 count,) = PointFocalMatrixRules.leaderBonus(level, prelaunchLeader, alreadyGranted);
        if (count == 0) revert BonusUnavailable();

        ledger.grantedBonuses[memberId] |= bit;
        for (uint8 index = 0; index < count; index++) {
            _open(ledger, memberId, Origin.LeaderBonus, 0);
        }
    }

    function _open(Ledger storage ledger, bytes32 memberId, Origin origin, uint256 sourcePositionId)
        private
        returns (uint256 positionId)
    {
        positionId = ++ledger.lastPositionId;
        Position storage position = ledger.positions[positionId];
        position.memberId = memberId;
        position.sourcePositionId = sourcePositionId;
        position.highestLevel = 1;
        position.origin = origin;
        ledger.activeCount[memberId]++;
        ledger.reachedLevels[memberId] |= _levelBit(1);
        emit PositionOpened(positionId, memberId, origin, sourcePositionId);
        if (origin != Origin.Root) _enqueue(ledger, 1, positionId);
    }

    function _enqueue(Ledger storage ledger, uint8 level, uint256 positionId) private {
        ledger.waiting[level].positionIds.push(positionId);
        emit PositionQueued(level, positionId);
    }

    function _activePosition(Ledger storage ledger, uint256 positionId)
        private
        view
        returns (Position storage position)
    {
        position = ledger.positions[positionId];
        if (position.memberId == bytes32(0)) revert UnknownPosition();
        if (position.closed) revert PositionClosed();
    }

    function _levelBit(uint8 level) private pure returns (uint16) {
        return uint16(1) << (level - 1);
    }
}
