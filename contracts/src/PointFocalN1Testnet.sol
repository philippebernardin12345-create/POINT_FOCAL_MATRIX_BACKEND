// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @notice N1 entry receipt for self-funded test transactions on BSC Testnet.
contract PointFocalN1Testnet {
    uint256 public constant BSC_TESTNET_CHAIN_ID = 97;
    uint256 public constant DONATION = 0.0018 ether;
    uint256 public constant GAS_SEED = 0.0002 ether;
    uint256 public constant ENTRY_AMOUNT = DONATION + GAS_SEED;

    address payable public immutable testTreasury;
    mapping(address wallet => bytes32 memberReference) public entries;

    error TestnetOnly(uint256 chainId);
    error InvalidTreasury();
    error InvalidReference();
    error IncorrectAmount(uint256 received);
    error AlreadyEntered();
    error TransferFailed();

    event N1Entered(address indexed wallet, bytes32 indexed memberReference, uint256 amount);

    constructor(address payable treasury) {
        if (block.chainid != BSC_TESTNET_CHAIN_ID) revert TestnetOnly(block.chainid);
        if (treasury == address(0) || treasury == address(this)) revert InvalidTreasury();
        testTreasury = treasury;
    }

    /// @param memberReference Opaque reference assigned by the backend to this wallet.
    function enterN1(bytes32 memberReference) external payable {
        if (block.chainid != BSC_TESTNET_CHAIN_ID) revert TestnetOnly(block.chainid);
        if (memberReference == bytes32(0)) revert InvalidReference();
        if (msg.value != ENTRY_AMOUNT) revert IncorrectAmount(msg.value);
        if (entries[msg.sender] != bytes32(0)) revert AlreadyEntered();

        entries[msg.sender] = memberReference;
        (bool sent,) = testTreasury.call{value: msg.value}("");
        if (!sent) revert TransferFailed();

        emit N1Entered(msg.sender, memberReference, msg.value);
    }
}
