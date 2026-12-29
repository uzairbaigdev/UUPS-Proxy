// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

/// @title UUPSProxy
/// @author Uzair Baig
/// @notice A minimal ERC-1967 proxy for UUPS (Universal Upgradeable Proxy
///         Standard, ERC-1822) implementations, written from scratch.
/// @dev The proxy itself contains no upgrade logic. It only stores the
///      implementation address in the ERC-1967 implementation slot and
///      delegatecalls every incoming call to that implementation, so all
///      state lives in the proxy while the logic can be swapped by the
///      implementation's own `upgradeToAndCall` function (see
///      {UUPSUpgradeable}). Because the upgrade function lives in the
///      implementation, a future implementation that omits it can never be
///      upgraded again — that is the core UUPS trade-off.
contract UUPSProxy {
    /// @notice ERC-1967 implementation slot:
    ///         `bytes32(uint256(keccak256("eip1967.proxy.implementation")) - 1)`.
    /// @dev This pseudo-random slot is used instead of slot 0 so the proxy's
    ///      implementation pointer can never collide with the
    ///      implementation contract's own storage variables.
    bytes32 internal constant IMPLEMENTATION_SLOT = 0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc;

    /// @notice Emitted when the implementation is set at deployment.
    /// @dev The same event is emitted by {UUPSUpgradeable} on every upgrade,
    ///      as required by ERC-1967.
    event Upgraded(address indexed implementation);

    /// @notice The given implementation is the zero address or has no code.
    error ERC1967InvalidImplementation(address implementation);

    /// @notice A delegatecall to the implementation failed during setup.
    error FailedInitialization();

    /// @param implementation_ Address of the first implementation contract.
    /// @param data Optional initialization call, delegatecalled into the
    ///        implementation in the proxy's storage context (for example an
    ///        encoded `initialize(owner)` call). Pass empty bytes to skip it,
    ///        though initializing atomically at deployment is strongly
    ///        recommended so nobody can front-run the initializer.
    constructor(address implementation_, bytes memory data) payable {
        _setImplementation(implementation_);
        if (data.length > 0) {
            (bool success, bytes memory returndata) = implementation_.delegatecall(data);
            if (!success) {
                // Bubble up the implementation's revert reason if there is one.
                if (returndata.length > 0) {
                    assembly {
                        revert(add(returndata, 0x20), mload(returndata))
                    }
                }
                revert FailedInitialization();
            }
        }
    }

    /// @notice Returns the current implementation address from the ERC-1967 slot.
    function implementation() public view returns (address impl) {
        assembly {
            impl := sload(IMPLEMENTATION_SLOT)
        }
    }

    /// @notice Forwards every call to the implementation via delegatecall.
    fallback() external payable {
        _delegate(implementation());
    }

    /// @notice Accepts plain ETH transfers and forwards them like {fallback},
    ///         so the implementation decides how to handle received ETH.
    receive() external payable {
        _delegate(implementation());
    }

    /// @dev Stores `newImplementation` in the ERC-1967 slot after checking
    ///      that it is a deployed contract.
    function _setImplementation(address newImplementation) internal {
        if (newImplementation == address(0) || newImplementation.code.length == 0) {
            revert ERC1967InvalidImplementation(newImplementation);
        }
        assembly {
            sstore(IMPLEMENTATION_SLOT, newImplementation)
        }
        emit Upgraded(newImplementation);
    }

    /// @dev Delegatecalls `impl` with the exact calldata received, then
    ///      returns or reverts with the exact returndata, so callers see the
    ///      implementation's behavior as if they had called it directly —
    ///      except that storage, balance, and `address(this)` are the proxy's.
    function _delegate(address impl) internal {
        assembly {
            // Copy calldata to memory.
            calldatacopy(0, 0, calldatasize())
            // Delegatecall the implementation, forwarding all remaining gas.
            let result := delegatecall(gas(), impl, 0, calldatasize(), 0, 0)
            // Copy the returndata to memory.
            returndatacopy(0, 0, returndatasize())
            switch result
            case 0 { revert(0, returndatasize()) }
            default { return(0, returndatasize()) }
        }
    }
}
