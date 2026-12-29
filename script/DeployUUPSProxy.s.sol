// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import { UUPSProxy } from "../src/UUPSProxy.sol";
import { CounterV1 } from "../src/CounterV1.sol";
import { CounterV2 } from "../src/CounterV2.sol";

/// @dev Minimal subset of Foundry's cheatcode interface, declared locally so
///      this project has zero external dependencies.
interface Vm {
    function startBroadcast() external;
    function stopBroadcast() external;
    function envOr(string calldata name, address defaultValue) external returns (address);
}

/// @title DeployUUPSProxy
/// @notice Deploys CounterV1 behind a UUPSProxy, initialized atomically in
///         the proxy constructor, and also deploys CounterV2 so the upgrade
///         target is ready when you want it.
/// @dev Usage (local Anvil):
///        anvil
///        OWNER_ADDRESS=<YOUR_ADDRESS> forge script \
///          script/DeployUUPSProxy.s.sol:DeployUUPSProxy \
///          --rpc-url http://127.0.0.1:8545 \
///          --private-key <ANVIL_PRIVATE_KEY> --broadcast
///
///      Usage (Sepolia): export SEPOLIA_RPC_URL, PRIVATE_KEY and
///      OWNER_ADDRESS, then
///        forge script script/DeployUUPSProxy.s.sol:DeployUUPSProxy \
///          --rpc-url sepolia --private-key $PRIVATE_KEY --broadcast
///
///      OWNER_ADDRESS is the account that will own the counter and be the
///      only one allowed to upgrade the proxy. It defaults to the script
///      sender if unset — set it explicitly to be safe.
///
///      To upgrade later, the owner calls, on the *proxy* address:
///        upgradeToAndCall(<CounterV2 address>, "")
///      for example with cast:
///        cast send <PROXY> "upgradeToAndCall(address,bytes)" <V2> 0x \
///          --rpc-url sepolia --private-key $PRIVATE_KEY
contract DeployUUPSProxy {
    Vm internal constant vm = Vm(0x7109709ECfa91a80626fF3989D68f67F5b1DD12D);

    function run() external returns (UUPSProxy proxy, CounterV1 implementationV1, CounterV2 implementationV2) {
        address owner = vm.envOr("OWNER_ADDRESS", msg.sender);

        vm.startBroadcast();
        implementationV1 = new CounterV1();
        proxy = new UUPSProxy(address(implementationV1), abi.encodeCall(CounterV1.initialize, (owner)));
        implementationV2 = new CounterV2();
        vm.stopBroadcast();
    }
}
