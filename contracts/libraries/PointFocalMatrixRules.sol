// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

/// @title PointFocalMatrixRules
/// @notice Pure, deterministic rules for POINT FOCAL MATRIX.
/// @dev This library deliberately does not implement matrix placement or fund custody.
library PointFocalMatrixRules {
    uint8 internal constant MAX_LEVEL = 12;

    uint256 internal constant N1_DONATION = 0.0018 ether;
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
    error MatrixFull(uint8 level);

    /// @notice Donation amount for the requested level: x3 through N4, then x4.
    function levelDonation(uint8 level) internal pure returns (uint256 amount) {
        if (level == 0 || level > MAX_LEVEL) revert InvalidLevel(level);

        amount = N1_DONATION;
        for (uint8 i = 2; i <= level; i++) {
            amount *= (i <= 4) ? 3 : 4;
        }
    }

    /// @notice The 0.002 BNB entry is the N1 donation plus the 0.0002 BNB gas seed.
    function initialEntryAmount() internal pure returns (uint256) {
        return N1_DONATION + ENTRY_GAS_BUFFER;
    }

    /// @notice Matrix capacity per level: two lines, each line grows x4 per level.
    /// @dev N1 = 2 + 4; N2 = 8 + 16; N3 = 32 + 64.
    function matrixLineCapacities(uint8 level)
        internal
        pure
        returns (uint256 line1, uint256 line2)
    {
        if (level == 0 || level > MAX_LEVEL) revert InvalidLevel(level);

        uint256 multiplier = uint256(4) ** uint256(level - 1);
        line1 = 2 * multiplier;
        line2 = 4 * multiplier;
    }

    /// @notice Map occupancy at a level to the next genealogy line and column.
    function nextMatrixSlot(uint8 level, uint256 occupied)
        internal
        pure
        returns (uint8 line, uint256 column)
    {
        (uint256 line1, uint256 line2) = matrixLineCapacities(level);
        uint8 firstLine = level * 2 - 1;
        if (occupied < line1) return (firstLine, occupied + 1);
        if (occupied < line1 + line2) return (firstLine + 1, occupied - line1 + 1);
        revert MatrixFull(level);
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

        if (level == MAX_LEVEL) return GainDestination.MEMBER;

        if (position == GainPosition.G6) return GainDestination.ROOT;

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

    /// @notice Selects the recipient of the one-time refund paid by N1 G1.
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

    /// @notice G1 purchases this many N1 positions and sends their entry cost to the root.
    function automaticPurchase(uint8 level)
        internal
        pure
        returns (uint8 count, uint256 rootAmount)
    {
        if (level == 0 || level > MAX_LEVEL) revert InvalidLevel(level);
        if (level == 1) return (0, 0);
        return (level, uint256(level) * initialEntryAmount());
    }

    /// @notice Quote a leader bonus. The caller tracks claims by member and level.
    function leaderBonus(uint8 level, bool prelaunchLeader, bool alreadyGranted)
        internal
        pure
        returns (uint8 count, uint256 gasSurplusRequired)
    {
        if (level == 0 || level > MAX_LEVEL) revert InvalidLevel(level);
        if (level < 5 || !prelaunchLeader || alreadyGranted) return (0, 0);
        count = 25;
        gasSurplusRequired = uint256(count) * initialEntryAmount();
    }

    /// @notice For acquired positions the 9% belongs to the position owner.
    function deductionRecipient(address member, address structuralSponsor, bool acquiredPosition)
        internal
        pure
        returns (address)
    {
        return acquiredPosition ? member : structuralSponsor;
    }

    /// @notice Quote the N2-N12 G1 settlement after any deduction on G1.
    function automaticPurchaseSettlement(uint8 level)
        internal
        pure
        returns (uint8 count, uint256 rootAmount, uint256 memberAmount)
    {
        (count, rootAmount) = automaticPurchase(level);
        if (count == 0) return (0, 0, 0);
        memberAmount = levelDonation(level);
        if (deductionPosition(level) == DeductionPosition.G1) {
            (memberAmount,,) = splitDeductedGain(memberAmount);
        }
        memberAmount -= rootAmount;
    }
}
