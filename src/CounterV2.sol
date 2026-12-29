// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import { CounterV1 } from "./CounterV1.sol";

/// @title CounterV2
/// @author Uzair Baig
/// @notice Version 2 of the upgradeable counter: adds `decrement()` and an
///         owner-only `setNumber()`, proving the proxy can gain new logic
///         while keeping its address and state.
/// @dev Upgrade-safety rules followed here:
///      - Inherits CounterV1, so every existing storage variable keeps its
///        exact slot (`owner`, `number`, and the base contract's layout).
///      - The only new state variable, `totalDecrements`, is *appended*
///        after all V1 variables.
///      - No variable is renamed, retyped, reordered, or removed.
///      - `initialize` is inherited unchanged and stays locked after V1
///        initialization, so upgrading needs no re-initialization.
contract CounterV2 is CounterV1 {
    /// @notice How many times {decrement} has been called. Appended after all
    ///         V1 storage variables, as upgrade safety requires.
    uint256 public totalDecrements;

    /// @notice Emitted whenever the counter is decremented.
    event NumberDecremented(uint256 newNumber);

    /// @notice Emitted when the owner sets the counter directly.
    event NumberSet(uint256 newNumber);

    /// @notice `decrement` was called while the counter was already zero.
    error CounterUnderflow();

    /// @notice Decrements the counter by one. Anyone may call this.
    /// @dev New in V2 — this function does not exist on the V1 implementation,
    ///      so it only becomes callable after the proxy is upgraded.
    function decrement() external {
        if (number == 0) revert CounterUnderflow();
        number -= 1;
        totalDecrements += 1;
        emit NumberDecremented(number);
    }

    /// @notice Sets the counter to an arbitrary value. Only the owner.
    /// @param newNumber The value to store in the proxy.
    function setNumber(uint256 newNumber) external onlyOwner {
        number = newNumber;
        emit NumberSet(newNumber);
    }

    /// @notice Returns the implementation version: 2 after the upgrade.
    function version() public pure override returns (uint256) {
        return 2;
    }
}
