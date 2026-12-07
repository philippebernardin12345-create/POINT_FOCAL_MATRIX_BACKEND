// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {PointFocalN1Testnet} from "../src/PointFocalN1Testnet.sol";

interface N1TestVm {
    function chainId(uint256 id) external;
    function deal(address account, uint256 amount) external;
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
    bytes32 private constant MEMBER = keccak256("test-member");
    uint256 private constant AMOUNT = 0.002 ether;

    PointFocalN1Testnet private entry;

    event N1Entered(address indexed wallet, bytes32 indexed memberReference, uint256 amount);

    function setUp() public {
        vm.chainId(97);
        vm.deal(address(this), 1 ether);
        entry = new PointFocalN1Testnet(TREASURY);
    }

    function testRecordsEntryAndEmitsReceipt() public {
        uint256 beforeBalance = TREASURY.balance;
        vm.expectEmit(true, true, false, true, address(entry));
        emit N1Entered(address(this), MEMBER, AMOUNT);
        entry.enterN1{value: AMOUNT}(MEMBER);
        require(entry.entries(address(this)) == MEMBER, "entry missing");
        require(TREASURY.balance == beforeBalance + AMOUNT, "wrong transfer");
        require(address(entry).balance == 0, "unexpected balance");
    }

    function testRejectsIncorrectAmount() public {
        vm.expectRevert(abi.encodeWithSelector(PointFocalN1Testnet.IncorrectAmount.selector, AMOUNT - 1));
        entry.enterN1{value: AMOUNT - 1}(MEMBER);
    }

    function testRejectsDuplicateWallet() public {
        entry.enterN1{value: AMOUNT}(MEMBER);
        vm.expectRevert(abi.encodeWithSelector(PointFocalN1Testnet.AlreadyEntered.selector));
        entry.enterN1{value: AMOUNT}(keccak256("another-member"));
    }

    function testRejectsMissingReference() public {
        vm.expectRevert(abi.encodeWithSelector(PointFocalN1Testnet.InvalidReference.selector));
        entry.enterN1{value: AMOUNT}(bytes32(0));
    }

    function testFailedTransferRollsBackEntry() public {
        PointFocalN1Testnet rejectingEntry = new PointFocalN1Testnet(payable(address(new RejectN1Funds())));
        vm.expectRevert(abi.encodeWithSelector(PointFocalN1Testnet.TransferFailed.selector));
        rejectingEntry.enterN1{value: AMOUNT}(MEMBER);
        require(rejectingEntry.entries(address(this)) == bytes32(0), "entry persisted");
    }

    function testCannotDeployOnMainnet() public {
        vm.chainId(56);
        vm.expectRevert(abi.encodeWithSelector(PointFocalN1Testnet.TestnetOnly.selector, 56));
        new PointFocalN1Testnet(TREASURY);
    }
}
