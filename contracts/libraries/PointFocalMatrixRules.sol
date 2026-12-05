// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

/// @title PointFocalMatrixRules
/// @notice Pure, deterministic rules for POINT FOCAL MATRIX.
/// @dev This library deliberately does not implement matrix placement or fund custody.
///      Those require the final placement/36-descendant routing algorithm to be specified.
library PointFocalMatrixRules {
    uint8 internal constant MAX_LEVEL = 12;

    uint256 internal constant BASE_D1 = 0.0018 ether;
    uint256 internal constant ENTRY_GAS_BUFFER = 0.0002 ether;

    enum FundingMode {
        SELF,
        KM,
        GAS_SURPLUS
    }

    enum GainPosition {
        G1,
        G2,
        G3,
        G4,
        G5,
        G6
    }

    enum GainDestination {
        MEMBER,
        UPGRADE,
        ROOT
    }

    enum DeductionPosition {
        G1,
        G5
    }

    error InvalidLevel(uint8 level);
    error InvalidGainPosition(uint8 position);

    /// @notice D1 for the requested level: x3 through N4, then x4.
    function levelDonation(uint8 level) internal pure returns (uint256 amount) {
        if (level == 0 || level > MAX_LEVEL) revert InvalidLevel(level);

        amount = BASE_D1;
        for (uint8 i = 2; i <= level; i++) {
            amount *= (i <= 4) ? 3 : 4;
        }
    }

    /// @notice Entry amount is D1 plus the separate 0.0002 BNB gas-buffer contribution.
    function initialEntryAmount() internal pure returns (uint256) {
        return BASE_D1 + ENTRY_GAS_BUFFER;
    }

    /// @notice Matrix capacity per level: two lines, each line grows x4 per level.
    /// @dev N1 = 2 + 4; N2 = 8 + 16; N3 = 32 + 64.
    function matrixLineCapacities(uint8 level)
        internal
        pure
        returns (uint256 line1, uint256 line2)
    {
        if (level == 0 || level > MAX_LEVEL) revert InvalidLevel(level);

        uint256 multiplier = 4 ** (level - 1);
        line1 = 2 * multiplier;
        line2 = 4 * multiplier;
    }

    /// @notice Six N1 positions each open six descendant positions: 6 x 6 = 36.
    /// @dev This is the stated propagation count, not the N2 two-line capacity (8 + 16).
    function firstLevelDescendantCount() internal pure returns (uint256) {
        return 36;
    }

    /// @notice Returns the destination rule for one of the six gains at a level.
    function gainDestination(uint8 level, GainPosition position)
        internal
        pure
        returns (GainDestination)
    {
        if (level == 0 || level > MAX_LEVEL) revert InvalidLevel(level);

        if (position == GainPosition.G6) return GainDestination.ROOT;

        if (level == MAX_LEVEL) return GainDestination.MEMBER;

        if (position == GainPosition.G1) return GainDestination.MEMBER;

        if (level <= 4 && position == GainPosition.G5) {
            return GainDestination.MEMBER;
        }

        return GainDestination.UPGRADE;
    }

    /// @notice N1-N4 deduction is charged to G5; N5-N12 deduction is charged to G1.
    function deductionPosition(uint8 level)
        internal
        pure
        returns (DeductionPosition)
    {
        if (level == 0 || level > MAX_LEVEL) revert InvalidLevel(level);
        return level <= 4 ? DeductionPosition.G5 : DeductionPosition.G1;
    }

    /// @notice Splits a gross gain into 90% member, 9% real sponsor, 1% gas buffer.
    /// @dev Remainder is assigned to the gas buffer so the split sums exactly to grossAmount.
    function splitDeductedGain(uint256 grossAmount)
        internal
        pure
        returns (uint256 memberAmount, uint256 sponsorAmount, uint256 gasAmount)
    {
        memberAmount = (grossAmount * 9_000) / 10_000;
        sponsorAmount = (grossAmount * 900) / 10_000;
        gasAmount = grossAmount - memberAmount - sponsorAmount;
    }

    /// @notice Selects the recipient of the one-time initial D1 refund.
    /// @dev KM recipient is the actual funding sponsor, not necessarily the structural sponsor.
    function initialRefundRecipient(
        FundingMode mode,
        address member,
        address fundingSponsor,
        address root
    ) internal pure returns (address) {
        if (mode == FundingMode.SELF) return member;
        if (mode == FundingMode.KM) return fundingSponsor;
        return root;
    }
}
