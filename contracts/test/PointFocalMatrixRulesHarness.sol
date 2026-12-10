// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "../libraries/PointFocalMatrixRules.sol";

/// @dev Test-only adapter exposing the library's internal pure functions.
contract PointFocalMatrixRulesHarness {
    function levelDonation(uint8 level) external pure returns (uint256) {
        return PointFocalMatrixRules.levelDonation(level);
    }

    function initialEntryAmount() external pure returns (uint256) {
        return PointFocalMatrixRules.initialEntryAmount();
    }

    function matrixLineCapacities(uint8 level)
        external
        pure
        returns (uint256 line1, uint256 line2)
    {
        return PointFocalMatrixRules.matrixLineCapacities(level);
    }

    function nextMatrixSlot(uint8 level, uint256 occupied)
        external pure returns (uint8, uint256)
    {
        return PointFocalMatrixRules.nextMatrixSlot(level, occupied);
    }

    function gainDestination(uint8 level, uint8 position)
        external
        pure
        returns (PointFocalMatrixRules.GainDestination)
    {
        require(position <= uint8(PointFocalMatrixRules.GainPosition.G6), "BAD_POSITION");
        return PointFocalMatrixRules.gainDestination(
            level,
            PointFocalMatrixRules.GainPosition(position)
        );
    }

    function deductionPosition(uint8 level)
        external
        pure
        returns (PointFocalMatrixRules.DeductionPosition)
    {
        return PointFocalMatrixRules.deductionPosition(level);
    }

    function splitDeductedGain(uint256 grossAmount)
        external
        pure
        returns (uint256 memberAmount, uint256 sponsorAmount, uint256 gasAmount)
    {
        return PointFocalMatrixRules.splitDeductedGain(grossAmount);
    }

    function initialRefundRecipient(
        uint8 mode,
        address member,
        address fundingSponsor,
        address root
    ) external pure returns (address) {
        require(mode <= uint8(PointFocalMatrixRules.FundingMode.GAS_SURPLUS), "BAD_MODE");
        return PointFocalMatrixRules.initialRefundRecipient(
            PointFocalMatrixRules.FundingMode(mode),
            member,
            fundingSponsor,
            root
        );
    }

    function automaticPurchaseSettlement(uint8 level)
        external pure returns (uint8, uint256, uint256)
    {
        return PointFocalMatrixRules.automaticPurchaseSettlement(level);
    }

    function leaderBonus(uint8 level, bool leader, bool alreadyGranted)
        external pure returns (uint8, uint256)
    {
        return PointFocalMatrixRules.leaderBonus(level, leader, alreadyGranted);
    }

    function deductionRecipient(address member, address sponsor, bool acquired)
        external pure returns (address)
    {
        return PointFocalMatrixRules.deductionRecipient(member, sponsor, acquired);
    }
}
