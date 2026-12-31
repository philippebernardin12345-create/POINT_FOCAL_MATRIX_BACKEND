// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

/// @notice Payment prototype for Point Focal Matrix on BSC Testnet.
/// @dev Positions recorded here are purchase entitlements. Matrix placement and
///      distribution of G1 are handled by the future progression engine.
contract PointFocalMatrixPaymentsV2 {
    uint256 public constant TESTNET_CHAIN_ID = 97;
    uint256 public constant DONATION_PER_POSITION = 0.0018 ether;
    uint256 public constant GAS_PER_POSITION = 0.0002 ether;
    uint256 public constant POSITION_PRICE = DONATION_PER_POSITION + GAS_PER_POSITION;

    enum Funding { Self, KM, RootReserve }

    struct Entry {
        address kmSponsor;
        address g1Recipient;
        bool registered;
        bool active;
    }

    address payable public immutable root;
    address public immutable registrar;
    mapping(address => Entry) public entries;
    mapping(address => uint256) public purchasedPositions;
    uint256 public rootReserve;
    uint256 public donationBalance;
    uint256 public gasBalance;

    error TestnetOnly();
    error Unauthorized();
    error InvalidEntry();
    error IncorrectAmount(uint256 expected, uint256 received);
    error InvalidPack();
    error InsufficientReserve();
    error TransferFailed();

    event EntryRegistered(address indexed member, address indexed kmSponsor);
    event EntryActivated(
        address indexed member, Funding funding, address indexed g1Recipient
    );
    event ReserveFunded(uint256 amount);
    event PackPurchased(address indexed buyer, uint256 firstPosition, uint256 quantity);
    event RootWithdrawal(uint256 amount);

    constructor(address payable rootWallet, address matrixRegistrar) {
        if (block.chainid != TESTNET_CHAIN_ID) revert TestnetOnly();
        if (rootWallet == address(0) || matrixRegistrar == address(0)) revert InvalidEntry();
        root = rootWallet;
        registrar = matrixRegistrar;
    }

    /// @dev The registrar is responsible for verifying wallet ownership and the
    ///      origin of the registration. An assigned KM sponsor is immutable.
    function registerEntry(address member, address kmSponsor) external {
        if (msg.sender != registrar) revert Unauthorized();
        if (member == address(0) || member == kmSponsor || entries[member].registered) {
            revert InvalidEntry();
        }
        entries[member] = Entry(kmSponsor, address(0), true, false);
        emit EntryRegistered(member, kmSponsor);
    }

    function payEntry(address member) external payable {
        Entry storage entry = pendingEntry(member);
        address payer = entry.kmSponsor == address(0) ? member : entry.kmSponsor;
        if (msg.sender != payer) revert Unauthorized();
        requireExactPayment(POSITION_PRICE);
        activate(member, entry, entry.kmSponsor == address(0) ? Funding.Self : Funding.KM, payer);
    }

    function fundReserve() external payable {
        if (msg.sender != root) revert Unauthorized();
        if (msg.value == 0) revert InvalidEntry();
        rootReserve += msg.value;
        emit ReserveFunded(msg.value);
    }

    /// @dev The caller must select the next eligible member from the Matrix FIFO.
    function fundEntryFromReserve(address member) external {
        if (msg.sender != registrar && msg.sender != root) revert Unauthorized();
        Entry storage entry = pendingEntry(member);
        if (entry.kmSponsor != address(0)) revert InvalidEntry();
        if (rootReserve < POSITION_PRICE) revert InsufficientReserve();
        rootReserve -= POSITION_PRICE;
        activate(member, entry, Funding.RootReserve, root);
    }

    function buyPack(uint256 quantity) external payable {
        if (!entries[msg.sender].active) revert InvalidEntry();
        if (quantity != 10 && quantity != 50 && quantity != 100) revert InvalidPack();
        requireExactPayment(quantity * POSITION_PRICE);

        uint256 firstPosition = purchasedPositions[msg.sender] + 1;
        purchasedPositions[msg.sender] += quantity;
        recordPayment(quantity);
        emit PackPurchased(msg.sender, firstPosition, quantity);
    }

    function withdrawRootDonations() external {
        if (msg.sender != root) revert Unauthorized();
        uint256 amount = donationBalance;
        if (amount == 0) return;
        donationBalance = 0;
        (bool sent,) = root.call{value: amount}("");
        if (!sent) revert TransferFailed();
        emit RootWithdrawal(amount);
    }

    function pendingEntry(address member) private view returns (Entry storage entry) {
        entry = entries[member];
        if (!entry.registered || entry.active) revert InvalidEntry();
    }

    function activate(address member, Entry storage entry, Funding funding, address g1Recipient) private {
        entry.active = true;
        entry.g1Recipient = g1Recipient;
        recordPayment(1);
        emit EntryActivated(member, funding, g1Recipient);
    }

    function recordPayment(uint256 quantity) private {
        donationBalance += quantity * DONATION_PER_POSITION;
        gasBalance += quantity * GAS_PER_POSITION;
    }

    function requireExactPayment(uint256 expected) private view {
        if (msg.value != expected) revert IncorrectAmount(expected, msg.value);
    }
}
