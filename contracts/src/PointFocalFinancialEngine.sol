// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title POINT FOCAL MATRIX financial calculation engine
/// @notice Pure calculations only. This library does not receive or transfer BNB.
library PointFocalFinancialEngine {
    uint8 internal constant MIN_LEVEL = 1;
    uint8 internal constant MAX_LEVEL = 12;
    uint256 internal constant D1 = 18 * 10 ** 14; // 0.0018 BNB, in wei

    struct Allocation {
        uint8 level;
        uint256 levelDonation;
        uint256[6] grossGains;      // G1 ... G6
        uint256[6] userAmounts;     // amounts paid personally to the member
        uint256[6] upgradeAmounts;  // amounts reserved for level upgrades
        uint256 sponsorCommission;  // 90% of the levy
        uint256 gasFund;            // 10% of the levy
        uint256 levy;
        uint256 rootAmount;         // G6, reserved for root repositioning
        uint256 userTotal;
        uint256 upgradeTotal;
    }

    error InvalidLevel(uint8 level);

    /// @notice Calculates all six gains and their destinations for a member's level.
    /// @dev N1-N4: levy is 10% of G1+G5 and is deducted only from G5.
    ///      N5-N11: levy is 10% of G1 and is deducted only from G1.
    ///      N12: G1-G5 are personal; levy remains applicable only to G1.
    ///      In every level, G6 is reserved for root repositioning.
    function quote(uint8 level) internal pure returns (Allocation memory a) {
        if (level < MIN_LEVEL || level > MAX_LEVEL) revert InvalidLevel(level);

        uint256 amount = D1;
        for (uint8 n = 2; n <= level; n++) {
            amount *= n <= 4 ? 3 : 4;
        }

        a.level = level;
        a.levelDonation = amount;

        for (uint256 i = 0; i < 6; i++) {
            a.grossGains[i] = amount;
        }

        a.rootAmount = amount; // G6

        if (level <= 4) {
            // G1 and G5 are both personal. The combined 10% levy is
            // charged exclusively against G5.
            a.levy = (amount * 2 * 10) / 100;
            a.sponsorCommission = (a.levy * 90) / 100;
            a.gasFund = a.levy - a.sponsorCommission;

            a.userAmounts[0] = amount;             // G1, untouched
            a.userAmounts[4] = amount - a.levy;    // G5, net
            a.upgradeAmounts[1] = amount;          // G2
            a.upgradeAmounts[2] = amount;          // G3
            a.upgradeAmounts[3] = amount;          // G4

            a.userTotal = a.userAmounts[0] + a.userAmounts[4];
            a.upgradeTotal = a.upgradeAmounts[1]
                + a.upgradeAmounts[2] + a.upgradeAmounts[3];
        } else {
            // From N5 onward, the levy is charged exclusively against G1.
            a.levy = (amount * 10) / 100;
            a.sponsorCommission = (a.levy * 90) / 100;
            a.gasFund = a.levy - a.sponsorCommission;
            a.userAmounts[0] = amount - a.levy; // G1, net

            if (level <= 11) {
                // N5-N11: G2-G5 remain fully reserved for upgrades.
                a.upgradeAmounts[1] = amount;
                a.upgradeAmounts[2] = amount;
                a.upgradeAmounts[3] = amount;
                a.upgradeAmounts[4] = amount;
                a.userTotal = a.userAmounts[0];
                a.upgradeTotal = amount * 4;
            } else {
                // N12 is lifetime: no further upgrade is required.
                // G2-G5 become personal gains, without any levy.
                a.userAmounts[1] = amount;
                a.userAmounts[2] = amount;
                a.userAmounts[3] = amount;
                a.userAmounts[4] = amount;
                a.userTotal = (amount * 5) - a.levy;
                a.upgradeTotal = 0;
            }
        }
    }
}
