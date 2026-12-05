// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "../src/PointFocalFinancialQuote.sol";

contract PointFocalFinancialQuoteTest {
    PointFocalFinancialQuote private quoteContract;

    constructor() {
        quoteContract = new PointFocalFinancialQuote();
    }

    function testPublicQuoteReturnsN12LifetimeAllocation() public view {
        PointFocalFinancialEngine.Allocation memory a = quoteContract.quote(12);
        require(a.userTotal == (a.levelDonation * 5) - a.levy, "N12 personal total");
        require(a.upgradeTotal == 0, "N12 upgrade must be zero");
        require(a.rootAmount == a.levelDonation, "N12 G6 root amount");
    }

    function testConservationForAllLevels() public view {
        for (uint8 level = 1; level <= 12; level++) {
            PointFocalFinancialEngine.Allocation memory a = quoteContract.quote(level);
            uint256 total = a.userTotal
                + a.upgradeTotal
                + a.sponsorCommission
                + a.gasFund
                + a.rootAmount;
            require(total == a.levelDonation * 6, "allocation does not conserve funds");
        }
    }

    function testInvalidLevelReverts() public {
        (bool lowOk,) = address(quoteContract).staticcall(
            abi.encodeWithSelector(quoteContract.quote.selector, uint8(0))
        );
        (bool highOk,) = address(quoteContract).staticcall(
            abi.encodeWithSelector(quoteContract.quote.selector, uint8(13))
        );
        require(!lowOk && !highOk, "invalid level accepted");
    }
}
