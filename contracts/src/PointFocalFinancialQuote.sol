// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "./PointFocalFinancialEngine.sol";

/// @title POINT FOCAL MATRIX read-only financial quote
/// @notice Exposes the approved allocation calculations to off-chain clients.
/// @dev This contract has no payable function and cannot transfer or hold BNB.
contract PointFocalFinancialQuote {
    function quote(uint8 level)
        external
        pure
        returns (PointFocalFinancialEngine.Allocation memory)
    {
        return PointFocalFinancialEngine.quote(level);
    }
}
