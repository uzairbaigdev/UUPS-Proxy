// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

/// @notice ERC-1822 proxiable interface: a UUPS implementation must expose
///         {proxiableUUID} so a proxy can verify it is upgrade-compatible.
interface IERC1822Proxiable {
    /// @notice Returns the ERC-1967 implementation slot this contract expects
    ///         to be called through.
    function proxiableUUID() external view returns (bytes32);
}

/// @title UUPSUpgradeable
/// @author Uzair Baig
/// @notice Abstract base contract that makes an implementation UUPS
///         upgradeable (ERC-1822) and initializable, written from scratch.
/// @dev In UUPS the upgrade function lives in the *implementation*, not the
///      proxy. Contracts inheriting this base must override
///      {_authorizeUpgrade} with their access control (for example
///      `onlyOwner`); without that check anyone could upgrade the proxy to a
///      malicious implementation.
///
///      It also provides Initializable-style guards: because a proxy cannot
///      run the implementation's constructor in its own storage context,
///      setup happens in an `initialize` function that must run exactly once.
///      Implementation contracts should call {_disableInitializers} in their
///      constructor so the implementation itself can never be initialized
///      (and taken over) directly.
abstract contract UUPSUpgradeable is IERC1822Proxiable {
    /// @notice ERC-1967 implementation slot, identical to the one in {UUPSProxy}.
    bytes32 internal constant IMPLEMENTATION_SLOT = 0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc;

    /// @dev Address of this implementation contract, captured at deployment.
    ///      Comparing it with `address(this)` at runtime tells us whether the
    ///      code is executing directly or through a proxy (delegatecall).
    address private immutable __self = address(this);

    /// @dev Initialization version: 0 = not initialized, 1 = initialized,
    ///      `type(uint64).max` = initializers permanently disabled.
    uint64 private _initialized;

    /// @dev True while an initializer/reinitializer is executing, which
    ///      allows nested initializer calls from parent contracts.
    bool private _initializing;

    /// @dev Reserved storage space so future versions of this base contract
    ///      can add variables without shifting derived contracts' layout.
    uint256[49] private __gap;

    /// @notice Emitted when the proxy is upgraded to a new implementation.
    event Upgraded(address indexed implementation);

    /// @notice Emitted when the contract is initialized or reinitialized.
    event Initialized(uint64 version);

    /// @notice `upgradeToAndCall` was called directly on the implementation,
    ///         or through a proxy that does not point at this implementation.
    error UUPSUnauthorizedCallContext();

    /// @notice The new implementation reports a proxiable UUID other than the
    ///         ERC-1967 implementation slot, so it is not UUPS-compatible.
    error UUPSUnsupportedProxiableUUID(bytes32 slot);

    /// @notice The new implementation is the zero address, has no code, or
    ///         does not implement ERC-1822 {proxiableUUID}.
    error ERC1967InvalidImplementation(address implementation);

    /// @notice ETH was sent with an upgrade that has no setup call to spend it.
    error ERC1967NonPayable();

    /// @notice An initializer/reinitializer was called in an invalid state
    ///         (already initialized, wrong version, or initializers disabled).
    error InvalidInitialization();

    /// @dev Restricts a function to execution through a proxy that currently
    ///      points at this implementation. This stops `upgradeToAndCall` from
    ///      being invoked on the bare implementation contract.
    modifier onlyProxy() {
        if (address(this) == __self || _getImplementation() != __self) {
            revert UUPSUnauthorizedCallContext();
        }
        _;
    }

    /// @dev Restricts a function to direct execution on the implementation
    ///      itself (never through a proxy).
    modifier notDelegated() {
        if (address(this) != __self) {
            revert UUPSUnauthorizedCallContext();
        }
        _;
    }

    /// @dev Guards an initializer so it can run exactly once, in the proxy's
    ///      storage context. The version is set *before* the body runs, so a
    ///      reentrant call cannot initialize twice.
    modifier initializer() {
        if (_initializing || _initialized != 0) revert InvalidInitialization();
        _initialized = 1;
        _initializing = true;
        _;
        _initializing = false;
        emit Initialized(1);
    }

    /// @dev Guards a reinitializer for upgrades that need new setup logic.
    ///      Each version may run once, and only in increasing order.
    modifier reinitializer(uint64 version) {
        if (_initializing || _initialized >= version) revert InvalidInitialization();
        _initialized = version;
        _initializing = true;
        _;
        _initializing = false;
        emit Initialized(version);
    }

    /// @inheritdoc IERC1822Proxiable
    /// @dev Only callable directly on the implementation, so an upgrade can
    ///      verify the *candidate* implementation before pointing at it.
    function proxiableUUID() external view override notDelegated returns (bytes32) {
        return IMPLEMENTATION_SLOT;
    }

    /// @notice Upgrades the proxy to `newImplementation`, optionally calling
    ///         it with `data` (for example a reinitializer) in the same
    ///         transaction.
    /// @dev Only callable through the proxy. Authorization is delegated to
    ///      {_authorizeUpgrade}, which derived contracts must override. The
    ///      candidate must prove UUPS compatibility via {proxiableUUID};
    ///      otherwise the proxy could be bricked by pointing it at a contract
    ///      with no upgrade function.
    /// @param newImplementation Address of the new implementation contract.
    /// @param data Optional setup call, delegatecalled after the upgrade.
    function upgradeToAndCall(address newImplementation, bytes memory data) external payable virtual onlyProxy {
        _authorizeUpgrade(newImplementation);

        if (newImplementation.code.length == 0) {
            revert ERC1967InvalidImplementation(newImplementation);
        }

        // Verify the candidate is UUPS-compatible before trusting it.
        try IERC1822Proxiable(newImplementation).proxiableUUID() returns (bytes32 slot) {
            if (slot != IMPLEMENTATION_SLOT) {
                revert UUPSUnsupportedProxiableUUID(slot);
            }
        } catch {
            revert ERC1967InvalidImplementation(newImplementation);
        }

        assembly {
            sstore(IMPLEMENTATION_SLOT, newImplementation)
        }
        emit Upgraded(newImplementation);

        if (data.length > 0) {
            (bool success, bytes memory returndata) = newImplementation.delegatecall(data);
            if (!success) {
                if (returndata.length > 0) {
                    assembly {
                        revert(add(returndata, 0x20), mload(returndata))
                    }
                }
                revert ERC1967InvalidImplementation(newImplementation);
            }
        } else if (msg.value > 0) {
            revert ERC1967NonPayable();
        }
    }

    /// @notice Returns the current initialization version (0 if never
    ///         initialized through this proxy).
    function initializedVersion() public view returns (uint64) {
        return _initialized;
    }

    /// @dev Permanently disables initializers. Implementation contracts call
    ///      this in their constructor so the bare implementation can never be
    ///      initialized or taken over; proxy storage is unaffected.
    function _disableInitializers() internal {
        if (_initializing) revert InvalidInitialization();
        if (_initialized != type(uint64).max) {
            _initialized = type(uint64).max;
            emit Initialized(type(uint64).max);
        }
    }

    /// @dev Reads the implementation address from the ERC-1967 slot of the
    ///      executing contract (the proxy, when called through one).
    function _getImplementation() internal view returns (address impl) {
        assembly {
            impl := sload(IMPLEMENTATION_SLOT)
        }
    }

    /// @notice Authorization hook for upgrades. Derived contracts MUST
    ///         override this with access control (for example `onlyOwner`)
    ///         and revert for unauthorized callers.
    /// @param newImplementation The candidate implementation being authorized.
    function _authorizeUpgrade(address newImplementation) internal virtual;
}
