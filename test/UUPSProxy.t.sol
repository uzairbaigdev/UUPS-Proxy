// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import { UUPSProxy } from "../src/UUPSProxy.sol";
import { UUPSUpgradeable } from "../src/UUPSUpgradeable.sol";
import { CounterV1 } from "../src/CounterV1.sol";
import { CounterV2 } from "../src/CounterV2.sol";

/// @dev Minimal subset of Foundry's cheatcode interface, declared locally so
///      this project has zero external dependencies.
interface Vm {
    function prank(address msgSender) external;
    function expectRevert(bytes4 revertData) external;
    function expectRevert(bytes calldata revertData) external;
    function expectRevert() external;
}

/// @dev A plain contract with no UUPS support: upgrading to it must revert.
contract NotUUPS {
    function ping() external pure returns (uint256) {
        return 1;
    }
}

/// @dev A contract that answers `proxiableUUID` with the wrong slot.
contract WrongUUID {
    function proxiableUUID() external pure returns (bytes32) {
        return bytes32(uint256(12345));
    }
}

/// @title UUPSProxyTest
/// @notice Tests for deployment, initialization, delegatecall behavior,
///         upgrading V1 -> V2 with state preservation, and every guard that
///         keeps unauthorized or incompatible upgrades from succeeding.
contract UUPSProxyTest {
    Vm internal constant vm = Vm(0x7109709ECfa91a80626fF3989D68f67F5b1DD12D);

    bytes32 internal constant ERC1967_IMPLEMENTATION_SLOT =
        0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc;

    CounterV1 internal implementationV1;
    UUPSProxy internal proxy;
    CounterV1 internal counter; // V1 interface pointed at the proxy

    address internal owner = address(0x0B1E9);
    address internal alice = address(0xA11CE);

    function setUp() public {
        implementationV1 = new CounterV1();
        // Initialize atomically in the proxy constructor, so the initializer
        // can never be front-run.
        proxy = new UUPSProxy(address(implementationV1), abi.encodeCall(CounterV1.initialize, (owner)));
        counter = CounterV1(address(proxy));
    }

    function _upgradeToV2() internal returns (CounterV2 implementationV2) {
        implementationV2 = new CounterV2();
        vm.prank(owner);
        counter.upgradeToAndCall(address(implementationV2), "");
    }

    function _assertEq(uint256 a, uint256 b, string memory message) internal pure {
        require(a == b, message);
    }

    function _assertEq(address a, address b, string memory message) internal pure {
        require(a == b, message);
    }

    function _assertTrue(bool condition, string memory message) internal pure {
        require(condition, message);
    }

    // ---------------------------------------------------------------------
    // Deployment and initialization
    // ---------------------------------------------------------------------

    function test_DeployProxy_InitializesThroughProxy() public view {
        _assertEq(counter.owner(), owner, "owner set through proxy");
        _assertEq(counter.number(), 0, "number starts at zero");
        _assertEq(counter.version(), 1, "version 1");
        _assertEq(counter.initializedVersion(), 1, "initialized once");
        _assertEq(proxy.implementation(), address(implementationV1), "proxy points at V1");
    }

    function test_Increment_ThroughProxy() public {
        vm.prank(alice); // Anyone may increment; state lives in the proxy.
        counter.increment();
        counter.increment();
        _assertEq(counter.number(), 2, "number incremented in proxy storage");
        _assertEq(implementationV1.number(), 0, "implementation storage untouched");
    }

    function test_Implementation_CannotBeInitialized() public {
        // The constructor disabled initializers on the implementation itself.
        vm.expectRevert(UUPSUpgradeable.InvalidInitialization.selector);
        implementationV1.initialize(alice);
    }

    function test_Reinitialize_ThroughProxyReverts() public {
        vm.expectRevert(UUPSUpgradeable.InvalidInitialization.selector);
        counter.initialize(alice);
        _assertEq(counter.owner(), owner, "owner unchanged");
    }

    function test_ProxyConstructor_ZeroImplementationReverts() public {
        vm.expectRevert(abi.encodeWithSelector(UUPSProxy.ERC1967InvalidImplementation.selector, address(0)));
        new UUPSProxy(address(0), "");
    }

    function test_ProxyConstructor_NonContractImplementationReverts() public {
        vm.expectRevert(abi.encodeWithSelector(UUPSProxy.ERC1967InvalidImplementation.selector, alice));
        new UUPSProxy(alice, ""); // An EOA has no code to delegatecall.
    }

    // ---------------------------------------------------------------------
    // Upgrading V1 -> V2
    // ---------------------------------------------------------------------

    function test_Upgrade_PreservesStateAndBumpsVersion() public {
        counter.increment();
        counter.increment();
        counter.increment();

        CounterV2 implementationV2 = _upgradeToV2();
        CounterV2 counterV2 = CounterV2(address(proxy));

        _assertEq(proxy.implementation(), address(implementationV2), "proxy points at V2");
        _assertEq(counterV2.number(), 3, "number preserved across upgrade");
        _assertEq(counterV2.owner(), owner, "owner preserved across upgrade");
        _assertEq(counterV2.version(), 2, "version 2 after upgrade");
        _assertEq(counterV2.totalDecrements(), 0, "new V2 variable starts at zero");
    }

    function test_V2Functions_WorkAfterUpgrade() public {
        counter.increment();
        counter.increment();
        _upgradeToV2();
        CounterV2 counterV2 = CounterV2(address(proxy));

        counterV2.decrement();
        _assertEq(counterV2.number(), 1, "decrement works");
        _assertEq(counterV2.totalDecrements(), 1, "decrements counted");

        vm.prank(owner);
        counterV2.setNumber(42);
        _assertEq(counterV2.number(), 42, "setNumber works");
    }

    function test_V2Functions_RevertBeforeUpgrade() public {
        // V1 has no decrement(); the delegatecall fails and bubbles up.
        vm.expectRevert();
        CounterV2(address(proxy)).decrement();
    }

    function test_UpgradeToAndCall_RunsSetupCall() public {
        CounterV2 implementationV2 = new CounterV2();
        bytes memory data = abi.encodeCall(CounterV2.setNumber, (42));

        vm.prank(owner);
        counter.upgradeToAndCall(address(implementationV2), data);

        _assertEq(CounterV2(address(proxy)).number(), 42, "setup call ran during upgrade");
        _assertEq(CounterV2(address(proxy)).version(), 2, "version 2 after upgrade");
    }

    function test_Reinitialize_AfterUpgradeReverts() public {
        _upgradeToV2();
        vm.expectRevert(UUPSUpgradeable.InvalidInitialization.selector);
        CounterV2(address(proxy)).initialize(alice);
        _assertEq(counter.owner(), owner, "owner unchanged after upgrade");
    }

    // ---------------------------------------------------------------------
    // Upgrade authorization and compatibility guards
    // ---------------------------------------------------------------------

    function test_UnauthorizedUpgrade_Reverts() public {
        CounterV2 implementationV2 = new CounterV2();
        vm.prank(alice);
        vm.expectRevert(CounterV1.NotOwner.selector);
        counter.upgradeToAndCall(address(implementationV2), "");
        _assertEq(proxy.implementation(), address(implementationV1), "still on V1");
    }

    function test_Upgrade_DirectlyOnImplementationReverts() public {
        CounterV2 implementationV2 = new CounterV2();
        // Bypassing the proxy: onlyProxy must reject this even for the owner.
        vm.prank(owner);
        vm.expectRevert(UUPSUpgradeable.UUPSUnauthorizedCallContext.selector);
        implementationV1.upgradeToAndCall(address(implementationV2), "");
    }

    function test_Upgrade_ToNonUUPSContractReverts() public {
        NotUUPS notUUPS = new NotUUPS();
        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(UUPSUpgradeable.ERC1967InvalidImplementation.selector, address(notUUPS)));
        counter.upgradeToAndCall(address(notUUPS), "");
    }

    function test_Upgrade_ToWrongUUIDContractReverts() public {
        WrongUUID wrongUUID = new WrongUUID();
        vm.prank(owner);
        vm.expectRevert(
            abi.encodeWithSelector(UUPSUpgradeable.UUPSUnsupportedProxiableUUID.selector, bytes32(uint256(12345)))
        );
        counter.upgradeToAndCall(address(wrongUUID), "");
    }

    function test_Upgrade_ToZeroAddressReverts() public {
        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(UUPSUpgradeable.ERC1967InvalidImplementation.selector, address(0)));
        counter.upgradeToAndCall(address(0), "");
    }

    function test_ProxiableUUID_ReturnsERC1967Slot() public view {
        _assertTrue(
            implementationV1.proxiableUUID() == ERC1967_IMPLEMENTATION_SLOT, "proxiableUUID is the ERC-1967 slot"
        );
    }

    function test_ProxiableUUID_ThroughProxyReverts() public {
        // notDelegated: the UUID check is only meaningful on the bare
        // implementation, never through a proxy.
        vm.expectRevert(UUPSUpgradeable.UUPSUnauthorizedCallContext.selector);
        counter.proxiableUUID();
    }

    // ---------------------------------------------------------------------
    // V2 behavior guards
    // ---------------------------------------------------------------------

    function test_Decrement_UnderflowReverts() public {
        _upgradeToV2();
        vm.expectRevert(CounterV2.CounterUnderflow.selector);
        CounterV2(address(proxy)).decrement();
    }

    function test_SetNumber_OnlyOwner() public {
        _upgradeToV2();
        vm.prank(alice);
        vm.expectRevert(CounterV1.NotOwner.selector);
        CounterV2(address(proxy)).setNumber(7);
    }

    function test_TransferOwnership_MovesUpgradeRights() public {
        vm.prank(owner);
        counter.transferOwnership(alice);

        CounterV2 implementationV2 = new CounterV2();

        // The old owner can no longer upgrade...
        vm.prank(owner);
        vm.expectRevert(CounterV1.NotOwner.selector);
        counter.upgradeToAndCall(address(implementationV2), "");

        // ...but the new owner can.
        vm.prank(alice);
        counter.upgradeToAndCall(address(implementationV2), "");
        _assertEq(CounterV2(address(proxy)).version(), 2, "new owner upgraded");
    }
}
