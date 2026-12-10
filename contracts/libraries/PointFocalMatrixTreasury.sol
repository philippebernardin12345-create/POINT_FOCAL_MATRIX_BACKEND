// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "./PointFocalMatrixPositions.sol";
import "./PointFocalMatrixSettlement.sol";

/// @notice BNB accounting for funded positions and settled gains.
/// @dev The calling contract authenticates funding and recipient configuration.
library PointFocalMatrixTreasury {
    using PointFocalMatrixPositions for PointFocalMatrixPositions.Ledger;

    struct State {
        uint256 gasReserve;
        mapping(uint256 => mapping(uint8 => uint256)) donationCredit;
        mapping(uint256 => uint256) upgradeReserve;
        mapping(address => uint256) withdrawable;
        mapping(uint256 => bool) fundedEntries;
    }

    error IncorrectEntryAmount();
    error EntryAlreadyFunded();
    error InsufficientDonationCredit();
    error InvalidRecipient();
    error NothingToWithdraw();
    error WithdrawalFailed();

    /// @notice Allocate the exact BNB entry payment received by the calling contract.
    function fundEntry(State storage state, uint256 positionId, uint256 received) internal {
        if (received != PointFocalMatrixRules.initialEntryAmount()) revert IncorrectEntryAmount();
        if (state.fundedEntries[positionId]) revert EntryAlreadyFunded();

        state.fundedEntries[positionId] = true;
        uint256 donation = PointFocalMatrixRules.levelDonation(1);
        state.donationCredit[positionId][1] = donation;
        state.gasReserve += received - donation;
    }

    /// @notice Allocate one funded donation and record its verified placement atomically.
    function settle(
        State storage state,
        PointFocalMatrixPositions.Ledger storage ledger,
        uint256 positionId,
        uint8 level,
        PointFocalMatrixRules.GainPosition gain,
        uint256 payingPositionId,
        PointFocalMatrixSettlement.Recipients memory recipients
    ) internal {
        uint256 amount = PointFocalMatrixRules.levelDonation(level);
        uint256 available = state.donationCredit[payingPositionId][level];
        if (available < amount) revert InsufficientDonationCredit();
        PointFocalMatrixSettlement.Distribution memory distribution =
            PointFocalMatrixSettlement.quote(level, gain, recipients);

        state.donationCredit[payingPositionId][level] = available - amount;
        ledger.recordPlacedGain(positionId, level, gain, payingPositionId);
        if (distribution.upgradeAmount != 0) {
            state.upgradeReserve[positionId] += distribution.upgradeAmount;
            uint8 nextLevel = level + 1;
            uint256 nextDonation = PointFocalMatrixRules.levelDonation(nextLevel);
            if (state.upgradeReserve[positionId] >= nextDonation) {
                state.upgradeReserve[positionId] -= nextDonation;
                state.donationCredit[positionId][nextLevel] += nextDonation;
                ledger.advance(positionId);
            }
        }
        state.gasReserve += distribution.gasAmount;
        _credit(state, recipients.member, distribution.memberAmount);
        _credit(state, recipients.root, distribution.rootAmount);
        _credit(state, distribution.deductionRecipient, distribution.deductionAmount);
        _credit(state, distribution.refundRecipient, distribution.refundAmount);
    }

    function withdraw(State storage state, address payable recipient) internal {
        uint256 amount = state.withdrawable[recipient];
        if (amount == 0) revert NothingToWithdraw();

        state.withdrawable[recipient] = 0;
        (bool sent,) = recipient.call{value: amount}("");
        if (!sent) revert WithdrawalFailed();
    }

    function _credit(State storage state, address recipient, uint256 amount) private {
        if (amount == 0) return;
        if (recipient == address(0)) revert InvalidRecipient();
        state.withdrawable[recipient] += amount;
    }
}
