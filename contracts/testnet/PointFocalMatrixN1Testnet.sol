// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "../libraries/PointFocalMatrixTreasury.sol";

/// @notice Testnet entry path for self-funded members and N1 settlement.
/// @dev BSC Testnet and local Hardhat only. Levels beyond N1 are outside this test contract.
contract PointFocalMatrixN1Testnet {
    using PointFocalMatrixPositions for PointFocalMatrixPositions.Ledger;
    using PointFocalMatrixTreasury for PointFocalMatrixTreasury.State;

    PointFocalMatrixPositions.Ledger private ledger;
    PointFocalMatrixTreasury.State private treasury;

    address public immutable root;

    error TestNetworkRequired();
    error InvalidRoot();
    error EntryNotPlaced();

    event EntryPaid(uint256 indexed positionId, address indexed member);

    constructor(address rootWallet) {
        if (block.chainid != 97 && block.chainid != 31337) revert TestNetworkRequired();
        if (rootWallet == address(0)) revert InvalidRoot();
        root = rootWallet;
        ledger.initializeRoot(_memberId(rootWallet));
    }

    /// @param sponsorPositionId Real sponsor's position, or zero for normal FIFO.
    function enter(uint256 sponsorPositionId) external payable returns (uint256 positionId) {
        positionId = sponsorPositionId == 0
            ? ledger.openEntry(_memberId(msg.sender))
            : ledger.openInvitedEntry(_memberId(msg.sender), sponsorPositionId);
        treasury.fundEntry(positionId, msg.value);
        emit EntryPaid(positionId, msg.sender);
        _placeAndSettle(2);
    }

    function placeWaitingN1(uint256 limit) external {
        _placeAndSettle(limit);
    }

    function _placeAndSettle(uint256 limit) private {
        PointFocalMatrixPositions.PendingPlacements storage waiting = ledger.waiting[1];
        uint256 first = waiting.head;
        uint256 placed = ledger.placeWaitingPositions(1, limit);
        for (uint256 index = first; index < first + placed; index++) {
            _settleN1(waiting.positionIds[index]);
        }
    }

    /// @notice Settle a placed N1 entry from its existing donation credit.
    function settleN1(uint256 payingPositionId) external {
        _settleN1(payingPositionId);
    }

    function _settleN1(uint256 payingPositionId) private {
        PointFocalMatrixPlacement.LevelQueue storage queue = ledger.placement.queues[1];
        uint256 matrixPositionId = queue.placements[payingPositionId].matrixPositionId;
        if (matrixPositionId == 0) revert EntryNotPlaced();

        // N1 always has two places on line 1 and four on line 2.
        PointFocalMatrixPlacement.Slot storage slot = queue.placements[payingPositionId];
        (uint256 firstLineCapacity,) = PointFocalMatrixRules.matrixLineCapacities(1);
        uint256 gainIndex = slot.line == 1 ? slot.column - 1 : firstLineCapacity + slot.column - 1;
        PointFocalMatrixPositions.Position storage position = ledger.positions[matrixPositionId];
        address member = _wallet(position.memberId);
        address sponsor = _wallet(position.realSponsorId);
        if (sponsor == address(0)) sponsor = root;
        PointFocalMatrixSettlement.Recipients memory recipients = PointFocalMatrixSettlement.Recipients({
            member: member,
            structuralSponsor: sponsor,
            fundingSponsor: address(0),
            root: root,
            acquiredPosition: position.origin == PointFocalMatrixPositions.Origin.Reposition,
            fundingMode: PointFocalMatrixRules.FundingMode.SELF
        });
        treasury.settle(
            ledger, matrixPositionId, 1, PointFocalMatrixRules.GainPosition(gainIndex), payingPositionId, recipients
        );
    }

    function entryStatus(uint256 positionId)
        external
        view
        returns (address member, address realSponsor, uint256 matrixPositionId, uint8 line, uint256 column)
    {
        PointFocalMatrixPositions.Position storage position = ledger.positions[positionId];
        PointFocalMatrixPlacement.Slot storage slot = ledger.placement.queues[1].placements[positionId];
        return (_wallet(position.memberId), _wallet(position.realSponsorId), slot.matrixPositionId, slot.line, slot.column);
    }

    function withdrawable(address member) external view returns (uint256) {
        return treasury.withdrawable[member];
    }

    function withdraw() external {
        treasury.withdraw(payable(msg.sender));
    }

    function _memberId(address member) private pure returns (bytes32) {
        return bytes32(uint256(uint160(member)));
    }

    function _wallet(bytes32 memberId) private pure returns (address) {
        return address(uint160(uint256(memberId)));
    }
}
