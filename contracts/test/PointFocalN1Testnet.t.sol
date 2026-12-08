// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {PointFocalN1Testnet} from "../src/PointFocalN1Testnet.sol";

interface N1TestVm {
    function chainId(uint256 id) external;
    function deal(address account, uint256 amount) external;
    function prank(address caller) external;
    function addr(uint256 privateKey) external returns (address);
    function sign(uint256 privateKey, bytes32 digest) external returns (uint8, bytes32, bytes32);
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

    uint256 private constant SIGNER_KEY = 0x123abc;
    address private signer;
    PointFocalN1Testnet private entry;

    event N1Entered(address indexed wallet, bytes32 indexed memberReference, address indexed realSponsor, uint256 amount);

    function setUp() public {
        vm.chainId(97);
        vm.deal(address(this), 1 ether);
        signer = vm.addr(SIGNER_KEY);
        entry = new PointFocalN1Testnet(TREASURY, ROOT, signer);
    }

    function testRecordsEntryAndEmitsReceipt() public {
        uint256 beforeBalance = TREASURY.balance;
        vm.expectEmit(true, true, true, true, address(entry));
        emit N1Entered(address(this), MEMBER, ROOT, AMOUNT);
        enterWithInvitation(entry, address(this), MEMBER, ROOT, AMOUNT);
        require(entry.entries(address(this)) == MEMBER, "entry missing");
        require(TREASURY.balance == beforeBalance + AMOUNT, "wrong transfer");
        require(address(entry).balance == 0, "unexpected balance");
        require(entry.realSponsors(address(this)) == ROOT, "sponsor missing");
    }

    function testRejectsIncorrectAmount() public {
        vm.expectRevert(abi.encodeWithSelector(PointFocalN1Testnet.IncorrectAmount.selector, AMOUNT - 1));
        enterWithInvitation(entry, address(this), MEMBER, ROOT, AMOUNT - 1);
    }

    function testRejectsDuplicateWallet() public {
        enterWithInvitation(entry, address(this), MEMBER, ROOT, AMOUNT);
        vm.expectRevert(abi.encodeWithSelector(PointFocalN1Testnet.AlreadyEntered.selector));
        enterWithInvitation(entry, address(this), keccak256("another-member"), ROOT, AMOUNT);
    }

    function testRejectsMissingReference() public {
        vm.expectRevert(abi.encodeWithSelector(PointFocalN1Testnet.InvalidReference.selector));
        enterWithInvitation(entry, address(this), bytes32(0), ROOT, AMOUNT);
    }

    function testTransferFailureRollsBackEntry() public {
        PointFocalN1Testnet rejectingEntry = new PointFocalN1Testnet(payable(address(new RejectN1Funds())), ROOT, signer);
        vm.expectRevert(abi.encodeWithSelector(PointFocalN1Testnet.TransferFailed.selector));
        enterWithInvitation(rejectingEntry, address(this), MEMBER, ROOT, AMOUNT);
        require(rejectingEntry.entries(address(this)) == bytes32(0), "entry persisted");
        require(rejectingEntry.realSponsors(address(this)) == address(0), "sponsor persisted");
    }

    function testRejectsSelfSponsorship() public {
        vm.expectRevert(abi.encodeWithSelector(PointFocalN1Testnet.InvalidSponsor.selector, address(this)));
        enterWithInvitation(entry, address(this), MEMBER, address(this), AMOUNT);
    }

    function testRejectsSponsorWhoHasNotEntered() public {
        address unknown = address(0x1234);
        vm.expectRevert(abi.encodeWithSelector(PointFocalN1Testnet.InvalidSponsor.selector, unknown));
        enterWithInvitation(entry, address(this), MEMBER, unknown, AMOUNT);
    }

    function enterFrom(address wallet, address sponsor) private {
        vm.deal(wallet, AMOUNT);
        enterWithInvitation(entry, wallet, keccak256(abi.encode(wallet)), sponsor, AMOUNT);
    }

    function makeProof(PointFocalN1Testnet contract_, address wallet, bytes32 memberRef, address sponsor)
        private returns (PointFocalN1Testnet.InvitationProof memory proof)
    {
        proof.deadline = block.timestamp + 1 days;
        bytes32 payload = keccak256(abi.encode(
            block.chainid, address(contract_), wallet, memberRef, sponsor, proof.deadline
        ));
        bytes32 digest = keccak256(abi.encodePacked("\x19Ethereum Signed Message:\n32", payload));
        (proof.v, proof.r, proof.s) = vm.sign(SIGNER_KEY, digest);
    }

    function enterWithInvitation(
        PointFocalN1Testnet contract_, address wallet, bytes32 memberRef, address sponsor, uint256 amount
    ) private {
        PointFocalN1Testnet.InvitationProof memory proof = makeProof(contract_, wallet, memberRef, sponsor);
        vm.prank(wallet);
        contract_.enterN1{value: amount}(memberRef, sponsor, proof);
    }

    function testInvitationCannotBeUsedByAnotherWallet() public {
        PointFocalN1Testnet.InvitationProof memory proof = makeProof(entry, address(0x123), MEMBER, ROOT);
        vm.expectRevert(abi.encodeWithSelector(PointFocalN1Testnet.InvalidInvitationProof.selector));
        entry.enterN1{value: AMOUNT}(MEMBER, ROOT, proof);
        require(entry.entries(address(this)) == bytes32(0), "wrong wallet admitted");
    }

    function testRequiresInvitedSponsor() public {
        vm.expectRevert(abi.encodeWithSelector(PointFocalN1Testnet.InvalidSponsor.selector, address(0)));
        enterWithInvitation(entry, address(this), MEMBER, address(0), AMOUNT);
        require(entry.entries(address(this)) == bytes32(0), "entry without invitation");
    }

    function testInvitationBeyondTwoKeepsSponsorAndUsesAnotherPosition() public {
        address first = address(0x101);
        enterFrom(first, ROOT);
        enterFrom(address(0x102), ROOT);
        enterWithInvitation(entry, address(this), MEMBER, ROOT, AMOUNT);
        require(entry.directChildren(ROOT) == 2, "direct capacity exceeded");
        require(entry.realSponsors(address(this)) == ROOT, "actual sponsor changed");
        require(entry.placementParents(address(this)) == first, "expected FIFO placement");
        require(entry.personalInviteCount(ROOT) == 3, "overflow invite not counted");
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

    function testPlacementsAdvanceN1ToN2InGainOrder() public {
        address member = address(0x114);
        address left = address(0x115);
        address right = address(0x116);
        enterFrom(member, ROOT);
        enterFrom(left, member);
        enterFrom(address(0x117), left);
        (uint8 interimGain, uint8 interimLevel,,,,,,) = entry.cycles(member);
        require(interimGain == 1 && interimLevel == 1, "early G3 credited");

        enterFrom(right, member);
        enterFrom(address(0x118), right);
        enterFrom(address(0x119), right);
        (interimGain, interimLevel,,,,,,) = entry.cycles(member);
        require(interimGain == 3 && interimLevel == 1, "G5 and G6 bypassed G4");

        enterFrom(address(0x120), left);
        (uint8 lastGain, uint8 level, address recipient, uint256 personal, uint256 upgrade,
            uint256 sponsorPart, uint256 gasPart, uint256 rootPart) = entry.cycles(member);
        require(lastGain == 6 && level == 2, "N2 not reached");
        require(recipient == ROOT && upgrade == 0.0054 ether, "wrong upgrade");
        require(personal == 0.00324 ether && sponsorPart == 0.000324 ether, "wrong split");
        require(gasPart == 0.000036 ether && rootPart == 0.0018 ether, "wrong gas or root");
        require(personal + upgrade + sponsorPart + gasPart + rootPart == 6 * entry.DONATION(), "unbalanced cycle");
        require(entry.sponsorCreditRecipients(member) == ROOT, "wrong sponsor recipient");

        enterFrom(address(0x121), address(0x117));
        (lastGain, level,,, upgrade,,,) = entry.cycles(member);
        require(lastGain == 6 && level == 2 && upgrade == 0.0054 ether, "third line credited N1");
    }

    function testLine3RecordsAllEightPositions() public {
        uint160 base = 0x200;
        address member = address(base + 1);
        enterFrom(member, ROOT);

        for (uint160 node = 2; node <= 15; ++node) {
            enterFrom(address(base + node), address(base + node / 2));
        }

        require(entry.line3Occupied(member) == 8, "wrong line 3 count");
        for (uint160 position = 0; position < 8; ++position) {
            require(entry.line3Positions(member, position) == address(base + 8 + position), "wrong line 3 position");
        }
        (uint8 lastGain, uint8 level,,, uint256 upgrade,,,) = entry.cycles(member);
        require(lastGain == 6 && level == 2 && upgrade == 0.0054 ether, "line 3 changed N1");
    }

    function testN2HasEightPlusSixteenPositions() public {
        uint160 base = 0x300;
        address member = address(base + 1);
        enterFrom(member, ROOT);
        for (uint160 node = 2; node <= 31; ++node) {
            enterFrom(address(base + node), address(base + node / 2));
        }

        require(entry.line3Occupied(member) + entry.line4Occupied(member) == 24, "wrong N2 capacity");
        require(entry.line4Occupied(member) == 16, "wrong line 4 count");
        for (uint160 position = 0; position < 16; ++position) {
            require(entry.line4Positions(member, position) == address(base + 16 + position), "wrong line 4 position");
        }
        (, uint8 level,,, uint256 upgrade,,,) = entry.cycles(member);
        require(level == 2 && upgrade == 0.0054 ether, "positions changed N1 settlement");
    }

    function testN2QuoteConservesSixGains() public view {
        PointFocalN1Testnet.N1Allocation memory a = entry.quoteN2();
        require(a.personalGains[0] == 0.0054 ether && a.personalGains[4] == 0.00432 ether, "personal gains");
        require(a.sponsorShare == 0.000972 ether && a.gasShare == 0.000108 ether, "levy split");
        require(a.repositioning[5] == 0.0054 ether, "root share");
        uint256 upgrade = a.upgrade[1] + a.upgrade[2] + a.upgrade[3];
        require(upgrade == 0.0162 ether, "N3 reserve");
        require(a.personalGains[0] + a.personalGains[4] + a.sponsorShare + a.gasShare +
            upgrade + a.repositioning[5] == 0.0324 ether, "unbalanced N2");
    }

    function testPreviewN2SeparatesSponsorUpgradeAndRoot() public {
        address upgradeSponsor = address(0x401);
        address realSponsor = address(0x402);
        address member = address(0x403);
        enterFrom(upgradeSponsor, ROOT);
        enterFrom(realSponsor, upgradeSponsor);
        enterFrom(member, realSponsor);

        (PointFocalN1Testnet.N1Allocation memory a, PointFocalN1Testnet.N2Recipients memory recipients) =
            entry.previewN2(member);
        require(a.upgrade[1] == 0.0054 ether, "wrong N2 G2");
        require(recipients.member == member, "wrong member");
        require(recipients.upgradeSponsor == upgradeSponsor, "wrong upgrade sponsor");
        require(recipients.realSponsor == realSponsor, "wrong commission recipient");
        require(recipients.root == ROOT, "wrong repositioning recipient");

        (, recipients) = entry.previewN2(upgradeSponsor);
        require(recipients.upgradeSponsor == ROOT, "missing root fallback");
    }

    function recordN2Donation(address member, uint256 donationId) private {
        vm.prank(TREASURY);
        entry.recordLevelTestDonation(member, 2, bytes32(donationId));
    }

    function testN2CreditsEachDonationWithoutWaitingForPositions() public {
        uint160 base = 0x500;
        address member = address(base + 1);
        for (uint160 i = 1; i <= 7; ++i) {
            enterFrom(address(base + i), i == 1 ? ROOT : address(base + i / 2));
        }
        require(entry.line3Occupied(member) == 0 && entry.line4Occupied(member) == 0, "unexpected N2 placements");

        recordN2Donation(member, 1);
        (uint8 gain,,, uint256 personal, uint256 reserve,,,) = entry.laterCycles(member, 2);
        require(gain == 1 && personal == 0.0054 ether && reserve == 0, "G1 pending");

        vm.expectRevert(abi.encodeWithSelector(PointFocalN1Testnet.InvalidOrRepeatedDonation.selector));
        recordN2Donation(member, 1);

        recordN2Donation(member, 2);
        (gain,,,, reserve,,,) = entry.laterCycles(member, 2);
        require(gain == 2 && reserve == 0.0054 ether, "G2 pending");
        recordN2Donation(member, 3);
        recordN2Donation(member, 4);
        recordN2Donation(member, 5);
        (gain,,, personal, reserve,,,) = entry.laterCycles(member, 2);
        require(gain == 5 && personal == 0.00972 ether && reserve == 0.0162 ether, "G5 pending");
        recordN2Donation(member, 6);
        (uint8 lastGain,, address recipient,,, uint256 sponsorPart, uint256 gasPart, uint256 rootPart) =
            entry.laterCycles(member, 2);
        require(lastGain == 6 && recipient == ROOT, "wrong upgrade recipient");
        require(sponsorPart == 0.000972 ether && gasPart == 0.000108 ether && rootPart == 0.0054 ether, "wrong split");

        vm.expectRevert(abi.encodeWithSelector(PointFocalN1Testnet.LevelNotOpen.selector));
        recordN2Donation(member, 7);
    }

    function testN4FundsN5ButWaitsForSixPersonalInvitations() public {
        uint160 base = 0x600;
        address member = address(base + 1);
        for (uint160 i = 1; i <= 7; ++i) {
            enterFrom(address(base + i), i == 1 ? ROOT : address(base + i / 2));
        }
        for (uint8 level = 2; level <= 4; ++level) {
            for (uint8 gain = 1; gain <= 6; ++gain) {
                vm.prank(TREASURY);
                entry.recordLevelTestDonation(member, level, keccak256(abi.encode(level, gain)));
                (uint8 lastGain, uint8 recordedLevel,,,,,,) = entry.laterCycles(member, level);
                require(lastGain == gain && recordedLevel == level, "gain not credited immediately");
                if (level == 4 && gain == 1) {
                    (,,, uint256 netG1,, uint256 sponsorG1, uint256 gasG1,) = entry.laterCycles(member, 4);
                    require(netG1 == 0.04374 ether && sponsorG1 == 0.004374 ether && gasG1 == 0.000486 ether, "levy not applied on G1");
                }
            }
        }
        (,,, uint256 personal, uint256 reserve, uint256 sponsor, uint256 gasPart, uint256 rootPart) =
            entry.laterCycles(member, 4);
        require(personal == 0.04374 ether && reserve == 0.1944 ether, "wrong N4 totals");
        require(sponsor == 0.004374 ether && gasPart == 0.000486 ether && rootPart == 0.0486 ether, "wrong N4 split");
        (, uint8 n5Level,,,,,,) = entry.laterCycles(member, 5);
        require(n5Level == 0, "N5 opened before six invites");
        for (uint160 i = 8; i <= 11; ++i) {
            enterFrom(address(base + i), member);
        }
        (uint8 stars, uint256 remaining, bool eligibleN5, bool eligibleN9) = entry.phaseProgress(member);
        require(stars == 2 && remaining == 6 && eligibleN5 && !eligibleN9, "N5 threshold or second counter");
        for (uint160 i = 12; i <= 17; ++i) {
            enterFrom(address(base + i), member);
        }
        (stars, remaining, eligibleN5, eligibleN9) = entry.phaseProgress(member);
        require(stars == 2 && remaining == 0 && eligibleN5 && eligibleN9, "wrong N9 eligibility");
    }

    function testN8FinishesAndWaitsForTwelfthPersonalInvitation() public {
        uint160 base = 0x700;
        address member = address(base + 1);
        for (uint160 i = 1; i <= 7; ++i) {
            enterFrom(address(base + i), i == 1 ? ROOT : address(base + i / 2));
        }
        for (uint160 i = 8; i <= 16; ++i) {
            enterFrom(address(base + i), member);
        }
        require(entry.personalInviteCount(member) == 11, "wrong personal invite count");

        for (uint8 level = 2; level <= 8; ++level) {
            for (uint8 gain = 1; gain <= 6; ++gain) {
                vm.prank(TREASURY);
                entry.recordLevelTestDonation(member, level, keccak256(abi.encode(level, gain)));
            }
        }
        (uint8 lastGain,,, uint256 personal, uint256 reserve,,,) = entry.laterCycles(member, 8);
        require(lastGain == 6 && personal == 11.19744 ether && reserve == 49.7664 ether, "N8 settlement incomplete");
        (uint8 stars, uint256 remaining,, bool eligibleN9) = entry.phaseProgress(member);
        require(stars == 2 && remaining == 1 && !eligibleN9, "N9 should still wait");

        enterFrom(address(base + 17), member);
        (stars, remaining,, eligibleN9) = entry.phaseProgress(member);
        require(stars == 3 && remaining == 0 && eligibleN9, "N9 not unlocked");
        verifyN12Settlement(member);
    }

    function finishLevels(address member, uint8 first, uint8 last) private {
        for (uint8 level = first; level <= last; ++level) {
            for (uint8 gain = 1; gain <= 6; ++gain) {
                vm.prank(TREASURY);
                entry.recordLevelTestDonation(member, level, keccak256(abi.encode(member, level, gain)));
            }
        }
    }

    function verifyN12Settlement(address member) private {
        finishLevels(member, 9, 12);
        (uint8 gain,,, uint256 personal, uint256 reserve, uint256 sponsor, uint256 gasPart, uint256 rootPart) =
            entry.laterCycles(member, 12);
        require(gain == 6 && reserve == 0, "N12 incomplete");
        require(personal == 14332.7232 ether && sponsor == 1433.27232 ether, "wrong N12 personal or sponsor");
        require(gasPart == 159.25248 ether && rootPart == 3185.0496 ether, "wrong N12 gas or root");
        (, uint8 nextLevel,,,,,,) = entry.laterCycles(member, 13);
        require(nextLevel == 0, "advanced past N12");
    }

    function testRollUpCreditsOpenAncestorButRetainsWaitingReserve() public {
        uint160 base = 0x800;
        address ancestor = address(base + 1);
        address waiting = address(base + 2);
        for (uint160 i = 1; i <= 11; ++i) {
            enterFrom(address(base + i), i == 1 ? ROOT : address(base + i / 2));
        }
        finishLevels(waiting, 2, 4);
        bytes32 rolledDonation = keccak256("roll-up donation");
        vm.expectRevert(abi.encodeWithSelector(PointFocalN1Testnet.NoEligibleRollUpAncestor.selector));
        vm.prank(TREASURY);
        entry.recordLevelTestDonation(waiting, 5, rolledDonation);

        for (uint160 i = 12; i <= 15; ++i) enterFrom(address(base + i), ancestor);
        finishLevels(ancestor, 2, 4);

        vm.prank(TREASURY);
        entry.recordLevelTestDonation(waiting, 5, rolledDonation);
        (uint8 gain,,, uint256 personal,,,,) = entry.laterCycles(ancestor, 5);
        require(gain == 1 && personal == 0.17496 ether, "eligible ancestor not credited");
        (,,,, uint256 reserve,,,) = entry.laterCycles(waiting, 4);
        (, uint8 level,,,,,,) = entry.laterCycles(waiting, 5);
        require(reserve == 0.1944 ether && level == 0, "waiting member reserve moved");
    }

    function testCannotDeployOnMainnet() public {
        vm.chainId(56);
        vm.expectRevert(abi.encodeWithSelector(PointFocalN1Testnet.TestnetOnly.selector, 56));
        new PointFocalN1Testnet(TREASURY, ROOT, signer);
    }
}
