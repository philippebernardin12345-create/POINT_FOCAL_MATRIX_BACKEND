// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "./PointFocalMatrixRules.sol";

/// @notice Computes the complete distribution of one donation before settlement.
library PointFocalMatrixSettlement {
    struct Recipients {
        address member;
        address structuralSponsor;
        address fundingSponsor;
        address root;
        bool acquiredPosition;
        PointFocalMatrixRules.FundingMode fundingMode;
    }

    struct Distribution {
        uint256 memberAmount;
        uint256 upgradeAmount;
        uint256 rootAmount;
        uint256 gasAmount;
        address deductionRecipient;
        uint256 deductionAmount;
        address refundRecipient;
        uint256 refundAmount;
        uint8 positionsPurchased;
        bool repositions;
    }

    function quote(uint8 level, PointFocalMatrixRules.GainPosition gain, Recipients memory recipients)
        internal
        pure
        returns (Distribution memory distribution)
    {
        uint256 amount = PointFocalMatrixRules.levelDonation(level);
        PointFocalMatrixRules.GainDestination destination = PointFocalMatrixRules.gainDestination(level, gain);

        if (destination == PointFocalMatrixRules.GainDestination.UPGRADE) {
            distribution.upgradeAmount = amount;
            return distribution;
        }

        if (destination == PointFocalMatrixRules.GainDestination.ROOT) {
            distribution.rootAmount = amount;
            distribution.repositions = true;
            return distribution;
        }

        if (level == 1 && gain == PointFocalMatrixRules.GainPosition.G1) {
            distribution.refundRecipient = PointFocalMatrixRules.initialRefundRecipient(
                recipients.fundingMode, recipients.member, recipients.fundingSponsor, recipients.root
            );
            distribution.refundAmount = amount;
            return distribution;
        }

        PointFocalMatrixRules.DeductionPosition deduction = PointFocalMatrixRules.deductionPosition(level);
        if (
            (gain == PointFocalMatrixRules.GainPosition.G1 && deduction == PointFocalMatrixRules.DeductionPosition.G1)
                || (gain == PointFocalMatrixRules.GainPosition.G5 && deduction == PointFocalMatrixRules.DeductionPosition.G5)
        ) {
            (amount, distribution.deductionAmount, distribution.gasAmount) =
                PointFocalMatrixRules.splitDeductedGain(amount);
            distribution.deductionRecipient = PointFocalMatrixRules.deductionRecipient(
                recipients.member, recipients.structuralSponsor, recipients.acquiredPosition
            );
        }

        if (gain == PointFocalMatrixRules.GainPosition.G1) {
            (distribution.positionsPurchased, distribution.rootAmount) = PointFocalMatrixRules.automaticPurchase(level);
            amount -= distribution.rootAmount;
        }
        distribution.memberAmount = amount;
    }
}
