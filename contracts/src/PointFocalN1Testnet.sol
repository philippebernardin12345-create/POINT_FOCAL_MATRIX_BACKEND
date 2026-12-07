// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @notice N1 entry receipt for self-funded test transactions on BSC Testnet.
contract PointFocalN1Testnet {
    uint256 public constant BSC_TESTNET_CHAIN_ID = 97;
    uint256 public constant DONATION = 0.0018 ether;
    uint256 public constant GAS_SEED = 0.0002 ether;
    uint256 public constant ENTRY_AMOUNT = DONATION + GAS_SEED;

    struct N1Allocation {
        uint256[6] personalGains;
        uint256[6] upgrade;
        uint256[6] repositioning;
        uint256 sponsorShare;
        uint256 gasShare;
    }

    address payable public immutable testTreasury;
    address public immutable rootSponsor;
    mapping(address wallet => address sponsor) public realSponsors;
    mapping(address wallet => address parent) public placementParents;
    mapping(address wallet => uint8 count) public directChildren;
    address[] private placementQueue;
    uint256 private nextPlacement;
    mapping(address wallet => bytes32 memberReference) public entries;

    error TestnetOnly(uint256 chainId);
    error InvalidTreasury();
    error InvalidReference();
    error InvalidSponsor(address sponsor);
    error IncorrectAmount(uint256 received);
    error AlreadyEntered();
    error SponsorAtCapacity(address sponsor);
    error TransferFailed();

    event N1Entered(address indexed wallet, bytes32 indexed memberReference, address indexed realSponsor, uint256 amount);

    event N1Placed(address indexed wallet, address indexed parent, bool viaFifo);

    constructor(address payable treasury, address root) {
        if (block.chainid != BSC_TESTNET_CHAIN_ID) revert TestnetOnly(block.chainid);
        if (treasury == address(0) || treasury == address(this)) revert InvalidTreasury();
        if (root == address(0) || root == address(this)) revert InvalidSponsor(root);
        testTreasury = treasury;
        rootSponsor = root;
        placementQueue.push(root);
    }

    /// @notice Shows the N1 distribution without transferring funds.
    /// @dev The 9% and 1% shares are based on G1 + G5 and deducted from G5.
    function quoteN1() external pure returns (N1Allocation memory allocation) {
        uint256 personalGross = DONATION * 2;
        allocation.sponsorShare = personalGross * 9 / 100;
        allocation.gasShare = personalGross / 100;
        allocation.personalGains[0] = DONATION;
        allocation.personalGains[4] = DONATION - allocation.sponsorShare - allocation.gasShare;
        allocation.upgrade[1] = DONATION;
        allocation.upgrade[2] = DONATION;
        allocation.upgrade[3] = DONATION;
        allocation.repositioning[5] = DONATION;
    }

    /// @param memberReference Opaque reference assigned by the backend to this wallet.
    /// @param realSponsor Personal inviter, or zero to request FIFO placement.
    function enterN1(bytes32 memberReference, address realSponsor) external payable {
        if (block.chainid != BSC_TESTNET_CHAIN_ID) revert TestnetOnly(block.chainid);
        if (memberReference == bytes32(0)) revert InvalidReference();
        if (msg.value != ENTRY_AMOUNT) revert IncorrectAmount(msg.value);
        if (msg.sender == rootSponsor || entries[msg.sender] != bytes32(0)) revert AlreadyEntered();

        address parent;
        if (realSponsor == address(0)) {
            while (directChildren[placementQueue[nextPlacement]] == 2) {
                ++nextPlacement;
            }
            parent = placementQueue[nextPlacement];
        } else {
            if (
                realSponsor == msg.sender ||
                (realSponsor != rootSponsor && entries[realSponsor] == bytes32(0))
            ) revert InvalidSponsor(realSponsor);
            if (directChildren[realSponsor] == 2) revert SponsorAtCapacity(realSponsor);
            parent = realSponsor;
        }

        entries[msg.sender] = memberReference;
        realSponsors[msg.sender] = realSponsor;
        placementParents[msg.sender] = parent;
        ++directChildren[parent];
        placementQueue.push(msg.sender);
        (bool sent,) = testTreasury.call{value: msg.value}("");
        if (!sent) revert TransferFailed();

        emit N1Entered(msg.sender, memberReference, realSponsor, msg.value);
        emit N1Placed(msg.sender, parent, realSponsor == address(0));
    }
}
