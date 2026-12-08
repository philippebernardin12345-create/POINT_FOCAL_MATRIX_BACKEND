// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {PointFocalN1Testnet} from "../src/PointFocalN1Testnet.sol";

interface N1TestVm {
    function chainId(uint256 id) external;
    function deal(address account, uint256 amount) external;
    function prank(address caller) external;
    function expectRevert(bytes calldata reason) external;
    function expectEmit(bool, bool, bool, bool, address emitter) external;
}

contract RejectN1Funds {
    receive() external payable {
        revert();
    }
}

contract PointFocalN1TestnetTest {
    N1TestVm private constant vm = N1TestVm(address(uint160(uint256(keccak256("hevm cheat code")))));
    address payable private constant TREASURY = payable(address(0xBEEF));
    address private constant ROOT = address(0xCAFE);
    bytes32 private constant MEMBER = keccak256("test-member");
    uint256 private constant AMOUNT = 0.002 ether;

    PointFocalN1Testnet private entry;

    event N1Entered(address indexed wallet, bytes32 indexed memberReference, address indexed realSponsor, uint256 amount);

    function setUp() public {
        vm.chainId(97);
        vm.deal(address(this), 1 ether);
        entry = new PointFocalN1Testnet(TREASURY, ROOT);
    }

    function testRecordsEntryAndEmitsReceipt() public {
        uint256 beforeBalance = TREASURY.balance;
        vm.expectEmit(true, true, true, true, address(entry));
        emit N1Entered(address(this), MEMBER, ROOT, AMOUNT);
        entry.enterN1{value: AMOUNT}(MEMBER, ROOT);
        require(entry.entries(address(this)) == MEMBER, "entry missing");
        require(TREASURY.balance == beforeBalance + AMOUNT, "wrong transfer");
        require(address(entry).balance == 0, "unexpected balance");
        require(entry.realSponsors(address(this)) == ROOT, "sponsor missing");
    }

    function testRejectsIncorrectAmount() public {
        vm.expectRevert(abi.encodeWithSelector(PointFocalN1Testnet.IncorrectAmount.selector, AMOUNT - 1));
        entry.enterN1{value: AMOUNT - 1}(MEMBER, ROOT);
    }

    function testRejectsDuplicateWallet() public {
        entry.enterN1{value: AMOUNT}(MEMBER, ROOT);
        vm.expectRevert(abi.encodeWithSelector(PointFocalN1Testnet.AlreadyEntered.selector));
        entry.enterN1{value: AMOUNT}(keccak256("another-member"), ROOT);
    }

    function testRejectsMissingReference() public {
        vm.expectRevert(abi.encodeWithSelector(PointFocalN1Testnet.InvalidReference.selector));
        entry.enterN1{value: AMOUNT}(bytes32(0), ROOT);
    }

    function testFailedTransferRollsBackEntry() public {
        PointFocalN1Testnet rejectingEntry = new PointFocalN1Testnet(payable(address(new RejectN1Funds())), ROOT);
        vm.expectRevert(abi.encodeWithSelector(PointFocalN1Testnet.TransferFailed.selector));
        rejectingEntry.enterN1{value: AMOUNT}(MEMBER, ROOT);
        require(rejectingEntry.entries(address(this)) == bytes32(0), "entry persisted");
        require(rejectingEntry.realSponsors(address(this)) == address(0), "sponsor persisted");
    }

    function testRejectsSelfSponsorship() public {
        vm.expectRevert(abi.encodeWithSelector(PointFocalN1Testnet.InvalidSponsor.selector, address(this)));
        entry.enterN1{value: AMOUNT}(MEMBER, address(this));
    }

    function testRejectsSponsorWhoHasNotEntered() public {
        address unknown = address(0x1234);
        vm.expectRevert(abi.encodeWithSelector(PointFocalN1Testnet.InvalidSponsor.selector, unknown));
        entry.enterN1{value: AMOUNT}(MEMBER, unknown);
    }

    function enterFrom(address wallet, address sponsor) private {
        vm.deal(wallet, AMOUNT);
        vm.prank(wallet);
        entry.enterN1{value: AMOUNT}(keccak256(abi.encode(wallet)), sponsor);
    }

    function testDirectInviteConsumesOneOfTwoFifoPositions() public {
        address first = address(0x101);
        address second = address(0x102);
        address third = address(0x103);

        enterFrom(first, ROOT);
        enterFrom(second, address(0));
        enterFrom(third, address(0));

        require(entry.directChildren(ROOT) == 2, "root capacity");
        require(entry.realSponsors(first) == ROOT, "personal sponsor missing");
        require(entry.realSponsors(second) == address(0), "FIFO changed real sponsor");
        require(entry.placementParents(second) == ROOT, "oldest place not assigned");
        require(entry.placementParents(third) == first, "FIFO did not advance");
    }

    function testTwoDirectInvitationsExcludeSponsorFromFifo() public {
        address first = address(0x101);
        enterFrom(first, ROOT);
        enterFrom(address(0x102), ROOT);
        enterFrom(address(0x103), address(0));

        require(entry.placementParents(address(0x103)) == first, "full sponsor selected");
        vm.expectRevert(abi.encodeWithSelector(PointFocalN1Testnet.SponsorAtCapacity.selector, ROOT));
        entry.enterN1{value: AMOUNT}(MEMBER, ROOT);
    }

    function testN1AllocationRoutesAllSixDonations() public view {
        PointFocalN1Testnet.N1Allocation memory a = entry.quoteN1();
        require(a.personalGains[0] == 0.0018 ether, "G1");
        require(a.personalGains[4] == 0.00144 ether, "G5 net");
        require(a.upgrade[1] == 0.0018 ether && a.upgrade[2] == 0.0018 ether &&
            a.upgrade[3] == 0.0018 ether, "G2 to G4");
        require(a.repositioning[5] == 0.0018 ether, "G6");
        require(a.sponsorShare == 0.000324 ether, "sponsor share");
        require(a.gasShare == 0.000036 ether, "gas share");

        uint256 total = a.sponsorShare + a.gasShare;
        uint256 upgradeTotal;
        for (uint256 i = 0; i < 6; ++i) {
            total += a.personalGains[i] + a.upgrade[i] + a.repositioning[i];
            upgradeTotal += a.upgrade[i];
        }
        require(total == 6 * entry.DONATION(), "unbalanced allocation");
        require(upgradeTotal == 0.0054 ether, "N2 upgrade amount");
    }

    function testSixGainsAdvanceMemberToN2ExactlyOnce() public {
        address sponsor = address(0x113);
        address member = address(0x114);
        enterFrom(sponsor, ROOT);
        enterFrom(member, sponsor);

        for (uint8 gain = 1; gain <= 5; ++gain) {
            vm.prank(TREASURY);
            entry.recordTestGain(member, gain);
        }
        (, uint8 interimLevel,,,,,,) = entry.cycles(member);
        require(interimLevel == 1, "advanced before G6");

        vm.prank(TREASURY);
        entry.recordTestGain(member, 6);

        (uint8 lastGain, uint8 level, address recipient, uint256 personal, uint256 upgrade,
            uint256 sponsorPart, uint256 gasPart, uint256 rootPart) = entry.cycles(member);
        require(lastGain == 6 && level == 2, "N2 not reached");
        require(recipient == ROOT && upgrade == 0.0054 ether, "wrong upgrade");
        require(personal == 0.00324 ether && sponsorPart == 0.000324 ether, "wrong split");
        require(gasPart == 0.000036 ether && rootPart == 0.0018 ether, "wrong gas or root");
        require(personal + upgrade + sponsorPart + gasPart + rootPart == 6 * entry.DONATION(), "unbalanced cycle");

        vm.expectRevert(abi.encodeWithSelector(PointFocalN1Testnet.N1AlreadySettled.selector));
        vm.prank(TREASURY);
        entry.recordTestGain(member, 6);
    }

    function completeCycle(address member) private {
        for (uint8 gain = 1; gain <= 6; ++gain) {
            vm.prank(TREASURY);
            entry.recordTestGain(member, gain);
        }
    }

    function testRootSponsoredMemberCompletesCycle() public {
        address member = address(0x115);
        enterFrom(member, ROOT);

        vm.expectRevert(abi.encodeWithSelector(PointFocalN1Testnet.UnexpectedGain.selector, 1, 2));
        vm.prank(TREASURY);
        entry.recordTestGain(member, 2);

        completeCycle(member);
        (, uint8 level, address recipient,, uint256 upgrade,,,) = entry.cycles(member);
        require(level == 2 && recipient == ROOT && upgrade == 0.0054 ether, "root upgrade");
        require(entry.sponsorCreditRecipients(member) == ROOT, "root sponsor share");
    }

    function testFifoMemberCreditsStructuralSponsorAndCompletesCycle() public {
        address structuralSponsor = address(0x116);
        address member = address(0x118);
        enterFrom(structuralSponsor, ROOT);
        enterFrom(address(0x117), ROOT);
        enterFrom(member, address(0));

        completeCycle(member);
        (, uint8 level, address recipient,,, uint256 sponsorPart,,) = entry.cycles(member);
        require(level == 2 && recipient == ROOT, "FIFO upgrade");
        require(sponsorPart == 0.000324 ether, "FIFO sponsor share");
        require(entry.sponsorCreditRecipients(member) == structuralSponsor, "wrong structural sponsor");
        require(entry.realSponsors(member) == address(0), "real sponsor changed");
    }

    function testCannotDeployOnMainnet() public {
        vm.chainId(56);
        vm.expectRevert(abi.encodeWithSelector(PointFocalN1Testnet.TestnetOnly.selector, 56));
        new PointFocalN1Testnet(TREASURY, ROOT);
    }
}
