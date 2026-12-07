// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "../src/PointFocalFinancialEngine.sol";

/// @dev Foundry-compatible tests without external test-library dependencies.
contract PointFocalFinancialEngineTest {
    function testAllTwelveLevelAmounts() public pure {
        uint256[12] memory expected = [
            uint256(18 * 10 ** 14),
            uint256(54 * 10 ** 14),
            uint256(162 * 10 ** 14),
            uint256(486 * 10 ** 14),
            uint256(1944 * 10 ** 14),
            uint256(7776 * 10 ** 14),
            uint256(31104 * 10 ** 14),
            uint256(124416 * 10 ** 14),
            uint256(497664 * 10 ** 14),
            uint256(1990656 * 10 ** 14),
            uint256(7962624 * 10 ** 14),
            uint256(31850496 * 10 ** 14)
        ];

        for (uint8 level = 1; level <= 12; level++) {
            PointFocalFinancialEngine.Allocation memory a =
                PointFocalFinancialEngine.quote(level);
            require(a.levelDonation == expected[level - 1], "wrong level amount");
            require(a.rootAmount == expected[level - 1], "G6 must equal level amount");
        }
    }

    function testN1LevyComesOnlyFromG5() public pure {
        PointFocalFinancialEngine.Allocation memory a =
            PointFocalFinancialEngine.quote(1);

        require(a.grossGains[0] == 18 * 10 ** 14, "wrong G1 gross");
        require(a.userAmounts[0] == 18 * 10 ** 14, "G1 must remain untouched");
        require(a.levy == 0.00036 ether, "wrong N1 levy");
        require(a.sponsorCommission == 0.000324 ether, "wrong sponsor share");
        require(a.gasFund == 0.000036 ether, "wrong gas share");
        require(a.userAmounts[4] == 0.00144 ether, "wrong net G5");
        require(a.userTotal == 0.00324 ether, "wrong N1 personal total");
        require(a.upgradeTotal == 54 * 10 ** 14, "wrong N1 upgrade total");
    }

    function testN4LevyComesOnlyFromG5() public pure {
        PointFocalFinancialEngine.Allocation memory a =
            PointFocalFinancialEngine.quote(4);

        require(a.levy == 0.00972 ether, "wrong N4 levy");
        require(a.userAmounts[0] == a.levelDonation, "N4 G1 must be untouched");
        require(a.userAmounts[4] == a.levelDonation - a.levy, "wrong N4 net G5");
        require(a.sponsorCommission == (a.levy * 90) / 100, "wrong N4 sponsor share");
        require(a.gasFund == (a.levy * 10) / 100, "wrong N4 gas share");
        require(a.upgradeTotal == a.levelDonation * 3, "wrong N4 upgrade total");
    }

    function testN5LevyComesOnlyFromG1AndG2ToG5AreIntact() public pure {
        PointFocalFinancialEngine.Allocation memory a =
            PointFocalFinancialEngine.quote(5);

        require(a.levy == 0.01944 ether, "wrong N5 levy");
        require(a.sponsorCommission == 0.017496 ether, "wrong N5 sponsor share");
        require(a.gasFund == 0.001944 ether, "wrong N5 gas share");
        require(a.userAmounts[0] == a.levelDonation - a.levy, "wrong N5 net G1");
        require(a.upgradeAmounts[1] == a.levelDonation, "G2 altered");
        require(a.upgradeAmounts[2] == a.levelDonation, "G3 altered");
        require(a.upgradeAmounts[3] == a.levelDonation, "G4 altered");
        require(a.upgradeAmounts[4] == a.levelDonation, "G5 altered");
        require(a.upgradeTotal == a.levelDonation * 4, "wrong N5 upgrade total");
    }

    function testN11StillReservesG2ToG5ForUpgrades() public pure {
        PointFocalFinancialEngine.Allocation memory a =
            PointFocalFinancialEngine.quote(11);

        require(a.userAmounts[0] == a.levelDonation - a.levy, "wrong N11 G1");
        require(a.upgradeTotal == a.levelDonation * 4, "wrong N11 upgrade total");
        require(a.userAmounts[1] == 0 && a.userAmounts[2] == 0
            && a.userAmounts[3] == 0 && a.userAmounts[4] == 0,
            "N11 upgrade gains must not be personal");
    }

    function testN12FivePersonalGainsAndNoUpgrade() public pure {
        PointFocalFinancialEngine.Allocation memory a =
            PointFocalFinancialEngine.quote(12);

        uint256 levyBase = a.levelDonation * 5;
        require(a.levy == levyBase / 10, "wrong N12 levy");
        require(a.sponsorCommission == levyBase * 9 / 100, "wrong N12 sponsor share");
        require(a.gasFund == levyBase / 100, "wrong N12 gas share");
        require(a.userAmounts[0] == a.levelDonation - a.levy, "wrong N12 net G1");
        require(a.userAmounts[1] == a.levelDonation, "N12 G2 not personal");
        require(a.userAmounts[2] == a.levelDonation, "N12 G3 not personal");
        require(a.userAmounts[3] == a.levelDonation, "N12 G4 not personal");
        require(a.userAmounts[4] == a.levelDonation, "N12 G5 not personal");
        require(a.userTotal == (a.levelDonation * 5) - a.levy, "wrong N12 total");
        require(a.upgradeTotal == 0, "N12 must not fund upgrades");
        require(a.rootAmount == a.levelDonation, "N12 G6 must go to root");
    }

    function testSponsorAndGasAlwaysSumToLevy() public pure {
        for (uint8 level = 1; level <= 12; level++) {
            PointFocalFinancialEngine.Allocation memory a =
                PointFocalFinancialEngine.quote(level);
            require(
                a.sponsorCommission + a.gasFund == a.levy,
                "levy distribution mismatch"
            );
        }
    }
}
