// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import { UUPSUpgradeable } from "./UUPSUpgradeable.sol";

/// @title CounterV1
/// @author Uzair Baig
/// @notice Version 1 of an upgradeable counter, deployed behind {UUPSProxy}.
/// @dev Storage layout (in the proxy) — this order must never change in
///      future versions; new variables may only be appended after `number`:
///
///      - UUPSUpgradeable: `_initialized` + `_initializing` (packed), `__gap`
///      - CounterV1: `owner`, then `number`
///
///      The constructor disables initializers on the implementation itself;
///      the proxy is set up by calling {initialize} through it, atomically at
///      deployment.
contract CounterV1 is UUPSUpgradeable {
    /// @notice Account allowed to authorize upgrades and transfer ownership.
    address public owner;

    /// @notice The counter value, stored in the proxy.
    uint256 public number;

    /// @notice Emitted when the counter is initialized through the proxy.
    event CounterInitialized(address indexed owner);

    /// @notice Emitted whenever the counter is incremented.
    event NumberIncremented(uint256 newNumber);

    /// @notice Emitted when ownership changes hands.
    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);

    /// @notice The caller is not the owner.
    error NotOwner();

    /// @notice A zero address was given where a real account is required.
    error ZeroAddress();

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner();
        _;
    }

    /// @dev Locks the implementation contract itself: it can never be
    ///      initialized directly, only through a proxy.
    constructor() {
        _disableInitializers();
    }

    /// @notice Initializes the counter through the proxy. Runs exactly once.
    /// @param initialOwner Account that will own (and may upgrade) the proxy.
    function initialize(address initialOwner) external initializer {
        if (initialOwner == address(0)) revert ZeroAddress();
        owner = initialOwner;
        emit CounterInitialized(initialOwner);
        emit OwnershipTransferred(address(0), initialOwner);
    }

    /// @notice Increments the counter by one. Anyone may call this.
    function increment() external virtual {
        number += 1;
        emit NumberIncremented(number);
    }

    /// @notice Returns the implementation version. V2 overrides this with 2,
    ///         which makes it easy to confirm an upgrade took effect.
    function version() public pure virtual returns (uint256) {
        return 1;
    }

    /// @notice Transfers ownership (and with it, upgrade rights) to a new
    ///         account. Only the current owner may call this.
    function transferOwnership(address newOwner) external onlyOwner {
        if (newOwner == address(0)) revert ZeroAddress();
        emit OwnershipTransferred(owner, newOwner);
        owner = newOwner;
    }

    /// @dev Only the owner may authorize an upgrade of the proxy.
    function _authorizeUpgrade(address) internal override onlyOwner { }
}
