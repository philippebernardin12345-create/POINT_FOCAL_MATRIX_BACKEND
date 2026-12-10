// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "./PointFocalMatrixRules.sol";

/// @notice FIFO placement for each level, in matrix registration order.
/// @dev The calling contract determines eligibility and registers funded matrices.
library PointFocalMatrixPlacement {
    struct Matrix {
        uint256 positionId;
        uint256 occupied;
    }

    struct Slot {
        uint256 matrixPositionId;
        uint8 line;
        uint256 column;
    }

    struct LevelQueue {
        uint256 head;
        Matrix[] matrices;
        mapping(uint256 => bool) registered;
        mapping(uint256 => Slot) placements;
        mapping(uint256 => mapping(uint8 => uint256)) gainPayers;
    }

    struct State {
        mapping(uint8 => LevelQueue) queues;
    }

    error InvalidPosition();
    error MatrixAlreadyRegistered();
    error PositionAlreadyPlaced();
    error NoAvailableMatrix(uint8 level);

    event PositionPlaced(
        uint8 indexed level,
        uint256 indexed positionId,
        uint256 indexed matrixPositionId,
        uint8 line,
        uint256 column
    );

    event GainTriggered(
        uint8 indexed level,
        uint256 indexed matrixPositionId,
        uint256 indexed arrivingPositionId,
        PointFocalMatrixRules.GainPosition gain
    );

    function registerMatrix(State storage state, uint8 level, uint256 matrixPositionId) internal {
        PointFocalMatrixRules.matrixLineCapacities(level);
        if (matrixPositionId == 0) revert InvalidPosition();
        LevelQueue storage queue = state.queues[level];
        if (queue.registered[matrixPositionId]) revert MatrixAlreadyRegistered();

        queue.registered[matrixPositionId] = true;
        queue.matrices.push(Matrix({positionId: matrixPositionId, occupied: 0}));
    }

    function place(State storage state, uint8 level, uint256 positionId)
        internal
        returns (Slot memory slot)
    {
        (uint256 topCapacity, uint256 bottomCapacity) = PointFocalMatrixRules.matrixLineCapacities(level);
        if (positionId == 0) revert InvalidPosition();
        LevelQueue storage queue = state.queues[level];
        if (queue.placements[positionId].matrixPositionId != 0) revert PositionAlreadyPlaced();
        if (queue.head == queue.matrices.length) revert NoAvailableMatrix(level);

        Matrix storage matrix = queue.matrices[queue.head];
        return _assign(queue, matrix, level, positionId, topCapacity + bottomCapacity);
    }

    /// @notice Place an N1 invite in the sponsor branch rather than the global queue.
    /// @dev Select the oldest open matrix in that branch, starting with the sponsor.
    function placeInvite(State storage state, uint256 positionId, uint256 sponsorPositionId)
        internal
        returns (bool placed)
    {
        if (positionId == 0 || sponsorPositionId == 0 || positionId == sponsorPositionId) {
            revert InvalidPosition();
        }
        LevelQueue storage queue = state.queues[1];
        if (queue.placements[positionId].matrixPositionId != 0) revert PositionAlreadyPlaced();
        (uint256 topCapacity, uint256 bottomCapacity) = PointFocalMatrixRules.matrixLineCapacities(1);
        uint256 capacity = topCapacity + bottomCapacity;
        for (uint256 index = queue.head; index < queue.matrices.length; index++) {
            Matrix storage matrix = queue.matrices[index];
            if (matrix.occupied == capacity) continue;
            if (_belongsToBranch(queue, matrix.positionId, sponsorPositionId)) {
                _assign(queue, matrix, 1, positionId, capacity);
                return true;
            }
        }
        return false;
    }

    function _belongsToBranch(LevelQueue storage queue, uint256 positionId, uint256 sponsorPositionId)
        private
        view
        returns (bool)
    {
        for (uint256 depth = 0; positionId != 0 && depth < queue.matrices.length; depth++) {
            if (positionId == sponsorPositionId) return true;
            uint256 parent = queue.placements[positionId].matrixPositionId;
            if (parent == positionId) return false;
            positionId = parent;
        }
        return false;
    }

    function _assign(
        LevelQueue storage queue, Matrix storage matrix, uint8 level, uint256 positionId, uint256 capacity
    ) private returns (Slot memory slot) {
        (uint8 line, uint256 column) = PointFocalMatrixRules.nextMatrixSlot(level, matrix.occupied);
        slot = Slot({matrixPositionId: matrix.positionId, line: line, column: column});
        queue.placements[positionId] = slot;
        matrix.occupied++;
        while (queue.head < queue.matrices.length && queue.matrices[queue.head].occupied == capacity) {
            queue.head++;
        }

        emit PositionPlaced(level, positionId, slot.matrixPositionId, line, column);
        uint8 gainCount = uint8(PointFocalMatrixRules.GainPosition.G6) + 1;
        if (matrix.occupied <= gainCount) {
            uint8 gainIndex = uint8(matrix.occupied - 1);
            queue.gainPayers[slot.matrixPositionId][gainIndex] = positionId;
            emit GainTriggered(level, slot.matrixPositionId, positionId, PointFocalMatrixRules.GainPosition(gainIndex));
        }
    }
}
