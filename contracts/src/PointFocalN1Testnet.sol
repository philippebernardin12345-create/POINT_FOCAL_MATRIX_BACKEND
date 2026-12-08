// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @notice N1 entry receipt for self-funded test transactions on BSC Testnet.
contract PointFocalN1Testnet {
    uint256 public constant BSC_TESTNET_CHAIN_ID = 97;
    uint256 public constant DONATION = 0.0018 ether;
    uint256 public constant N2_DONATION = DONATION * 3;
    uint256 public constant GAS_SEED = 0.0002 ether;
    uint256 public constant ENTRY_AMOUNT = DONATION + GAS_SEED;

    struct N1Allocation {
        uint256[6] personalGains;
        uint256[6] upgrade;
        uint256[6] repositioning;
        uint256 sponsorShare;
        uint256 gasShare;
    }

    struct N2Recipients {
        address member;
        address upgradeSponsor;
        address realSponsor;
        address root;
    }

    struct N1Cycle {
        uint8 lastGain;
        uint8 level;
        address upgradeRecipient;
        uint256 personalCredit;
        uint256 upgradeCredit;
        uint256 sponsorCredit;
        uint256 gasCredit;
        uint256 rootCredit;
    }

    mapping(address member => N1Cycle) public cycles;
    mapping(address member => mapping(uint8 level => N1Cycle)) public laterCycles;
    mapping(bytes32 donationReference => bool) public testDonationsRecorded;
    mapping(address member => uint8 slot) public placementSlots;
    mapping(address member => address[8] positions) public line3Positions;
    mapping(address member => uint8 count) public line3Occupied;
    mapping(address member => address[16] positions) public line4Positions;
    mapping(address member => uint8 count) public line4Occupied;
    mapping(address member => uint8 mask) private occupiedGainSlots;
    mapping(address member => address recipient) public sponsorCreditRecipients;
    struct InvitationProof {
        uint256 deadline;
        uint8 v;
        bytes32 r;
        bytes32 s;
    }

    address public immutable invitationSigner;
    address payable public immutable testTreasury;
    address public immutable rootSponsor;
    mapping(address wallet => address sponsor) public realSponsors;
    mapping(address wallet => address parent) public placementParents;
    mapping(address wallet => uint8 count) public directChildren;
    mapping(address sponsor => uint256 count) public personalInviteCount;
    mapping(bytes32 memberReference => bool) public memberReferenceUsed;
    address[] private placementQueue;
    uint256 private nextPlacement;
    mapping(address wallet => bytes32 memberReference) public entries;

    error TestnetOnly(uint256 chainId);
    error InvalidTreasury();
    error InvalidReference();
    error UnknownMember();
    error LevelNotOpen();
    error NoEligibleRollUpAncestor();
    error TestOperatorRequired();
    error InvalidOrRepeatedDonation();
    error InvalidInvitationSigner();
    error InvalidInvitationProof();
    error InvalidSponsor(address sponsor);
    error IncorrectAmount(uint256 received);
    error AlreadyEntered();
    error MemberReferenceAlreadyUsed();
    error TransferFailed();

    event N1Entered(address indexed wallet, bytes32 indexed memberReference, address indexed realSponsor, uint256 amount);

    event N1Placed(address indexed wallet, address indexed parent, bool viaFifo);
    event Line3PositionFilled(address indexed member, uint8 indexed position, address indexed wallet);
    event Line4PositionFilled(address indexed member, uint8 indexed position, address indexed wallet);

    event N1GainRecorded(address indexed member, uint8 indexed gain);
    event LevelDonationRecorded(address indexed member, bytes32 indexed donationReference, uint8 indexed level, uint8 gain);
    event LevelDonationRolledUp(address indexed member, address indexed recipient, uint8 indexed level, bytes32 donationReference);
    event LevelCompleted(address indexed member, uint8 indexed level, uint256 upgradeReserve);
    event PhaseUnlocked(address indexed member, uint8 indexed level);
    event N2Reached(address indexed member, address indexed upgradeRecipient, uint256 fundedAmount);

    constructor(address payable treasury, address root, address signer) {
        if (block.chainid != BSC_TESTNET_CHAIN_ID) revert TestnetOnly(block.chainid);
        if (treasury == address(0) || treasury == address(this)) revert InvalidTreasury();
        if (root == address(0) || root == address(this)) revert InvalidSponsor(root);
        if (signer == address(0)) revert InvalidInvitationSigner();
        invitationSigner = signer;
        testTreasury = treasury;
        rootSponsor = root;
        placementQueue.push(root);
    }

    /// @notice Shows the N1 distribution without transferring funds.
    /// @dev The 9% and 1% shares are based on G1 + G5 and deducted from G5.
    function quoteN1() public pure returns (N1Allocation memory) {
        return quoteLevel(DONATION, false);
    }

    function quoteN2() external pure returns (N1Allocation memory) {
        return quoteLevel(N2_DONATION, false);
    }

    /// @notice Preview N2 beneficiaries for an existing member. The gas share is a buffer credit.
    function previewN2(address member) external view returns (N1Allocation memory, N2Recipients memory) {
        if (entries[member] == bytes32(0)) revert UnknownMember();
        return (
            quoteLevel(N2_DONATION, false),
            N2Recipients(member, upgradeRecipientFor(member), realSponsors[member], rootSponsor)
        );
    }

    function upgradeRecipientFor(address member) private view returns (address) {
        address grandparent = realSponsors[realSponsors[member]];
        return grandparent == address(0) ? rootSponsor : grandparent;
    }

    function quoteLevel(uint256 donation, bool fourUpgradeGains) private pure returns (N1Allocation memory allocation) {
        uint256 personalGross = fourUpgradeGains ? donation : donation * 2;
        allocation.sponsorShare = personalGross * 9 / 100;
        allocation.gasShare = personalGross / 100;
        uint256 levy = allocation.sponsorShare + allocation.gasShare;
        if (fourUpgradeGains) {
            allocation.personalGains[0] = donation - levy;
            allocation.upgrade[4] = donation;
        } else {
            allocation.personalGains[0] = donation;
            allocation.personalGains[4] = donation - levy;
        }
        allocation.upgrade[1] = donation;
        allocation.upgrade[2] = donation;
        allocation.upgrade[3] = donation;
        allocation.repositioning[5] = donation;
    }

    /// @param memberReference Opaque reference assigned by the backend to this wallet.
    /// @param invitedBy The sponsor resolved from a valid invitation.
    /// @param proof Signed authorization issued after the invitation is validated.
    function enterN1(bytes32 memberReference, address invitedBy, InvitationProof calldata proof) external payable {
        if (block.chainid != BSC_TESTNET_CHAIN_ID) revert TestnetOnly(block.chainid);
        if (memberReference == bytes32(0)) revert InvalidReference();
        if (msg.value != ENTRY_AMOUNT) revert IncorrectAmount(msg.value);
        if (msg.sender == rootSponsor || entries[msg.sender] != bytes32(0)) revert AlreadyEntered();

        address parent = invitedBy;
        if (parent == address(0) || parent == msg.sender ||
            (parent != rootSponsor && entries[parent] == bytes32(0))) {
            revert InvalidSponsor(parent);
        }
        if (memberReferenceUsed[memberReference]) revert MemberReferenceAlreadyUsed();

        bytes32 payload = keccak256(abi.encode(
            block.chainid, address(this), msg.sender, memberReference, invitedBy, proof.deadline
        ));
        bytes32 digest = keccak256(abi.encodePacked("\x19Ethereum Signed Message:\n32", payload));
        if (proof.deadline < block.timestamp ||
            ecrecover(digest, proof.v, proof.r, proof.s) != invitationSigner) {
            revert InvalidInvitationProof();
        }

        bool movedByFifo = directChildren[parent] == 2;
        if (movedByFifo) {
            while (directChildren[placementQueue[nextPlacement]] == 2) ++nextPlacement;
            parent = placementQueue[nextPlacement];
        }

        entries[msg.sender] = memberReference;
        memberReferenceUsed[memberReference] = true;
        cycles[msg.sender].level = 1;
        realSponsors[msg.sender] = invitedBy;
        ++personalInviteCount[invitedBy];
        tryUnlockPhase(invitedBy, 5, 6);
        tryUnlockPhase(invitedBy, 9, 12);
        placementQueue.push(msg.sender);
        placementParents[msg.sender] = parent;
        uint8 slot = ++directChildren[parent];
        placementSlots[msg.sender] = slot;
        (bool sent,) = testTreasury.call{value: msg.value}("");
        if (!sent) revert TransferFailed();

        emit N1Entered(msg.sender, memberReference, invitedBy, msg.value);
        emit N1Placed(msg.sender, parent, movedByFifo);
        recordAncestors(msg.sender, parent, slot);
    }

    function recordAncestors(address wallet, address parent, uint8 slot) private {
        recordPlacement(parent, slot);
        address grandparent = placementParents[parent];
        if (grandparent == address(0)) return;

        uint8 line2Position = (placementSlots[parent] - 1) * 2 + slot;
        recordPlacement(grandparent, 2 + line2Position);

        address ancestor = placementParents[grandparent];
        if (ancestor == address(0)) return;

        uint8 line3Position = (placementSlots[grandparent] - 1) * 4 + line2Position;
        line3Positions[ancestor][line3Position - 1] = wallet;
        ++line3Occupied[ancestor];
        emit Line3PositionFilled(ancestor, line3Position, wallet);

        address line4Owner = placementParents[ancestor];
        if (line4Owner == address(0)) return;

        uint8 line4Position = (placementSlots[ancestor] - 1) * 8 + line3Position;
        line4Positions[line4Owner][line4Position - 1] = wallet;
        ++line4Occupied[line4Owner];
        emit Line4PositionFilled(line4Owner, line4Position, wallet);
    }

    /// @dev Credits are simulated. Early second-line entries wait for preceding slots.
    function recordPlacement(address member, uint8 gainSlot) private {
        N1Cycle storage cycle = cycles[member];
        if (cycle.level != 1) return;

        uint8 occupied = occupiedGainSlots[member] | uint8(1 << (gainSlot - 1));
        occupiedGainSlots[member] = occupied;
        while (cycle.lastGain < 6 && (occupied & uint8(1 << cycle.lastGain)) != 0) {
            recordGain(member, cycle, cycle.lastGain + 1);
        }
    }

    function recordGain(address member, N1Cycle storage cycle, uint8 gain) private {
        if (gain == 2) {
            cycle.upgradeRecipient = upgradeRecipientFor(member);
        }

        N1Allocation memory allocation = quoteN1();
        uint256 index = gain - 1;
        cycle.personalCredit += allocation.personalGains[index];
        cycle.upgradeCredit += allocation.upgrade[index];
        cycle.rootCredit += allocation.repositioning[index];
        if (gain == 5) {
            sponsorCreditRecipients[member] = realSponsors[member];
            cycle.sponsorCredit = allocation.sponsorShare;
            cycle.gasCredit = allocation.gasShare;
        }

        cycle.lastGain = gain;
        emit N1GainRecorded(member, gain);
        if (gain == 6) {
            cycle.level = 2;
            laterCycles[member][2].level = 2;
            emit N2Reached(member, cycle.upgradeRecipient, cycle.upgradeCredit);
        }
    }

    /// @notice Simulate one incoming N2–N12 donation on testnet and credit its destination immediately.
    /// @dev The test operator supplies a unique reference. This entry point does not transfer funds.
    function recordLevelTestDonation(address member, uint8 level, bytes32 donationReference) external {
        if (block.chainid != BSC_TESTNET_CHAIN_ID) revert TestnetOnly(block.chainid);
        if (msg.sender != testTreasury) revert TestOperatorRequired();
        if (level < 2 || level > 12) revert LevelNotOpen();
        if ((level == 5 || level == 9) && laterCycles[member][level - 1].lastGain == 6 &&
            laterCycles[member][level].level == 0) {
            address waitingMember = member;
            member = findRollUpAncestor(member, level);
            emit LevelDonationRolledUp(waitingMember, member, level, donationReference);
        }
        N1Cycle storage cycle = laterCycles[member][level];
        if (cycle.level != level || cycle.lastGain == 6) revert LevelNotOpen();
        if (donationReference == bytes32(0) || testDonationsRecorded[donationReference]) {
            revert InvalidOrRepeatedDonation();
        }

        testDonationsRecorded[donationReference] = true;
        uint256 index = cycle.lastGain;
        uint256 donation = level <= 4
            ? DONATION * 3 ** (level - 1)
            : DONATION * 27 * 4 ** (level - 4);
        N1Allocation memory allocation = level == 12 ? quoteFinalLevel(donation) : quoteLevel(donation, level >= 4);
        cycle.personalCredit += allocation.personalGains[index];
        cycle.upgradeCredit += allocation.upgrade[index];
        cycle.rootCredit += allocation.repositioning[index];
        if (index == 1 && level < 12) cycle.upgradeRecipient = upgradeRecipientFor(member);
        if (index == (level >= 4 ? 0 : 4)) {
            cycle.sponsorCredit = allocation.sponsorShare;
            cycle.gasCredit = allocation.gasShare;
        }

        ++cycle.lastGain;
        emit LevelDonationRecorded(member, donationReference, level, cycle.lastGain);
        if (cycle.lastGain == 6) {
            emit LevelCompleted(member, level, cycle.upgradeCredit);
            if (level == 4) {
                tryUnlockPhase(member, 5, 6);
            } else if (level == 8) {
                tryUnlockPhase(member, 9, 12);
            } else if (level < 12) {
                laterCycles[member][level + 1].level = level + 1;
            }
        }
    }

    function findRollUpAncestor(address member, uint8 level) private view returns (address) {
        address ancestor = placementParents[member];
        while (ancestor != address(0)) {
            N1Cycle storage cycle = laterCycles[ancestor][level];
            if (cycle.level == level && cycle.lastGain < 6) return ancestor;
            ancestor = placementParents[ancestor];
        }
        revert NoEligibleRollUpAncestor();
    }

    function quoteFinalLevel(uint256 donation) private pure returns (N1Allocation memory allocation) {
        uint256 base = donation * 5;
        allocation.sponsorShare = base * 9 / 100;
        allocation.gasShare = base / 100;
        allocation.personalGains[0] = donation - allocation.sponsorShare - allocation.gasShare;
        for (uint256 i = 1; i <= 4; ++i) allocation.personalGains[i] = donation;
        allocation.repositioning[5] = donation;
    }

    function tryUnlockPhase(address member, uint8 level, uint256 requiredInvites) private {
        if (laterCycles[member][level - 1].lastGain == 6 && personalInviteCount[member] >= requiredInvites &&
            laterCycles[member][level].level == 0) {
            laterCycles[member][level].level = level;
            emit PhaseUnlocked(member, level);
        }
    }

    /// @notice Referral targets; actual badges depend on the highest level reached.
    function phaseProgress(address member)
        external view returns (uint8 stars, uint256 remaining, bool eligibleN5, bool eligibleN9)
    {
        if (entries[member] == bytes32(0)) revert UnknownMember();
        uint256 count = personalInviteCount[member];
        eligibleN5 = count >= 6;
        eligibleN9 = count >= 12;
        remaining = eligibleN9 ? 0 : (eligibleN5 ? 12 : 6) - count;
        stars = laterCycles[member][9].level == 9 ? 3 : laterCycles[member][5].level == 5 ? 2 : 1;
    }
}
