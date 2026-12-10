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
        (uint8 line, uint256 column) = PointFocalMatrixRules.nextMatrixSlot(level, matrix.occupied);
        slot = Slot({matrixPositionId: matrix.positionId, line: line, column: column});
        queue.placements[positionId] = slot;
        matrix.occupied++;
        if (matrix.occupied == topCapacity + bottomCapacity) queue.head++;

        emit PositionPlaced(level, positionId, slot.matrixPositionId, line, column);
        uint8 gainCount = uint8(PointFocalMatrixRules.GainPosition.G6) + 1;
        if (matrix.occupied <= gainCount) {
            emit GainTriggered(
                level, slot.matrixPositionId, positionId,
                PointFocalMatrixRules.GainPosition(matrix.occupied - 1)
            );
        }
    }
}
