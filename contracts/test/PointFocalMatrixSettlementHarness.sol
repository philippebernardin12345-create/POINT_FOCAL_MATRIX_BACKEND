// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "../libraries/PointFocalMatrixSettlement.sol";

contract PointFocalMatrixSettlementHarness {
    function quote(
        uint8 level,
        PointFocalMatrixRules.GainPosition gain,
        PointFocalMatrixSettlement.Recipients calldata recipients
    ) external pure returns (PointFocalMatrixSettlement.Distribution memory) {
        return PointFocalMatrixSettlement.quote(level, gain, recipients);
    }
}
