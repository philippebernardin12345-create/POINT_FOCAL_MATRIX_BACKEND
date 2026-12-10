// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "../libraries/PointFocalMatrixPlacement.sol";

/// @dev Test adapter. Registration and placement calls are unrestricted for tests.
contract PointFocalMatrixPlacementHarness {
    using PointFocalMatrixPlacement for PointFocalMatrixPlacement.State;

    PointFocalMatrixPlacement.State private state;

    function registerMatrix(uint8 level, uint256 matrixPositionId) external {
        state.registerMatrix(level, matrixPositionId);
    }

    function place(uint8 level, uint256 positionId) external {
        state.place(level, positionId);
    }

    function placement(uint8 level, uint256 positionId)
        external
        view
        returns (PointFocalMatrixPlacement.Slot memory)
    {
        return state.queues[level].placements[positionId];
    }
}
