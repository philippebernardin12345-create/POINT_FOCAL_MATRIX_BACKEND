// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "./PointFocalMatrixRules.sol";

/// @notice Position accounting shared by the settlement engine.
/// @dev The calling contract authenticates members and settles funds in the same
/// transaction as these calls. This library holds no funds and assigns no matrix slots.
library PointFocalMatrixPositions {
    uint8 private constant ALL_GAINS = 0x3f;

    enum Origin {
        Entry,
        Purchase,
        Reposition,
        LeaderBonus
    }

    struct Position {
        bytes32 memberId;
        uint256 sourcePositionId;
        uint8 highestLevel;
        uint8 completedLevels;
        Origin origin;
        bool closed;
        mapping(uint8 => uint8) settledGains;
    }

    struct Ledger {
        uint256 lastPositionId;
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

    event PositionOpened(
        uint256 indexed positionId,
        bytes32 indexed memberId,
        Origin origin,
        uint256 indexed sourcePositionId
    );
    event PositionClosedAtN12(uint256 indexed positionId);

    function openEntry(Ledger storage ledger, bytes32 memberId) internal returns (uint256) {
        if (memberId == bytes32(0)) revert InvalidMember();
        return _open(ledger, memberId, Origin.Entry, 0);
    }

    /// @notice Called when the upgrade to the next level has been funded.
    function advance(Ledger storage ledger, uint256 positionId) internal {
        Position storage position = _activePosition(ledger, positionId);
        if (position.highestLevel == PointFocalMatrixRules.MAX_LEVEL) revert FinalLevelReached();

        position.highestLevel++;
        ledger.reachedLevels[position.memberId] |= _levelBit(position.highestLevel);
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
