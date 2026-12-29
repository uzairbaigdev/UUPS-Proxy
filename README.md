# UUPS Proxy · Upgradeable Counter (V1 → V2)

A clean, dependency-free **Foundry + Solidity** implementation of the
**UUPS** upgrade pattern — [ERC-1822](https://eips.ethereum.org/EIPS/eip-1822)
with the [ERC-1967](https://eips.ethereum.org/EIPS/eip-1967) storage slot —
written completely from scratch, with no OpenZeppelin imports.

> **Saylani Bootcamp — Assignment #16 · UUPS Proxy** (assigned 12/10/2026)
> Author: [Uzair Baig](https://github.com/uzairbaigdev)

## What is a UUPS proxy?

A proxy contract holds the **state** (storage, balance, address users interact
with) and `delegatecall`s every call to a separate **implementation** contract
that holds the **logic**. Upgrading means pointing the proxy at a new
implementation — same address, same state, new code.

In the **UUPS** pattern (Universal Upgradeable Proxy Standard), the upgrade
function lives in the *implementation itself*, not in the proxy. That makes
the proxy tiny and cheap to deploy, but it also means every future
implementation must keep the upgrade function and its access control — an
implementation without it can never be upgraded again.

The implementation address is stored in the **ERC-1967 slot**
`0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc`
(`keccak256("eip1967.proxy.implementation") - 1`), a pseudo-random slot that
can never collide with the implementation's own storage variables.

```text
        User
          |  increment() / upgradeToAndCall(V2, "")
          v
   +--------------+   delegatecall    +------------------+
   |  UUPSProxy   | ----------------> |    CounterV1     |
   |  (state +    |                   |  owner, number   |
   |   ERC-1967   |                   |  version() = 1   |
   |   slot)      |                   +------------------+
   +--------------+                            |
          |  owner calls upgradeToAndCall      | _authorizeUpgrade:
          |  (logic lives in implementation)   | onlyOwner check
          v                                    v
   +--------------+   delegatecall    +------------------+
   |  UUPSProxy   | ----------------> |    CounterV2     |
   |  same state, |                   |  + decrement()   |
   |  same address|                   |  + setNumber()   |
   +--------------+                   |  version() = 2   |
                                      +------------------+
```

## Features

- ✅ `UUPSProxy` — minimal ERC-1967 proxy: constructor sets the implementation
  and atomically delegatecalls optional initialization data; `fallback` and
  `receive` delegatecall with exact return/revert bubbling
- ✅ `UUPSUpgradeable` — abstract base with `upgradeToAndCall`, the ERC-1822
  `proxiableUUID()` check, `onlyProxy` / `notDelegated` call-context guards,
  and an `_authorizeUpgrade` hook every implementation must protect
- ✅ Initializable-style guards: one-time `initializer`, versioned
  `reinitializer`, and `_disableInitializers()` so the bare implementation
  can never be initialized or taken over
- ✅ `CounterV1` — `initialize(owner)`, `increment()`, `version() = 1`,
  owner-only upgrade authorization
- ✅ `CounterV2` — adds `decrement()` and owner-only `setNumber()`,
  `version() = 2`, with storage appended only (see layout notes below)
- ✅ Upgrade safety checks: zero/non-contract implementations, non-UUPS
  contracts, and wrong-UUID contracts all revert instead of bricking the proxy
- ✅ Custom errors, events (`Upgraded`, `Initialized`, …), complete NatSpec,
  zero external dependencies
- ✅ 21 Foundry tests covering deployment, initialization, upgrading with
  state preservation, and every authorization/compatibility guard

## Project structure

```text
UUPS-Proxy/
├── src/
│   ├── UUPSProxy.sol         # ERC-1967 proxy (delegatecall fallback)
│   ├── UUPSUpgradeable.sol   # UUPS upgrade logic + initializer guards
│   ├── CounterV1.sol         # V1 implementation: increment()
│   └── CounterV2.sol         # V2 implementation: + decrement(), setNumber()
├── test/
│   └── UUPSProxy.t.sol       # 21 Foundry tests
├── script/
│   └── DeployUUPSProxy.s.sol # Deploys V1 + proxy (initialized) + V2
├── foundry.toml
└── README.md
```

## How the upgrade works

1. Deploy `CounterV1`, then deploy `UUPSProxy` with the V1 address and the
   encoded `initialize(owner)` call. Initialization happens **atomically** in
   the proxy constructor, so nobody can front-run it.
2. Users call the **proxy** address. Calls are delegatecalled into V1, but
   `owner` and `number` are read/written in the proxy's storage.
3. Deploy `CounterV2`. The owner calls `upgradeToAndCall(counterV2, "")`
   **on the proxy**. The V1 code executing in the proxy checks
   `_authorizeUpgrade` (only the owner), verifies V2's `proxiableUUID()`
   returns the ERC-1967 slot, then writes V2's address into that slot and
   emits `Upgraded`.
4. The proxy now delegatecalls V2. `number` and `owner` are untouched,
   `version()` returns `2`, and `decrement()` / `setNumber()` become
   available at the same address. An optional setup call can be passed as the
   second argument to `upgradeToAndCall` and runs in the same transaction.

## Upgrade safety & storage layout

The one rule that keeps upgrades safe: **never change the order, type, or
meaning of existing storage variables — only append new ones.**

Verified layout (`forge inspect CounterV2 storage-layout`):

| Slot | Variable | Introduced in |
| --- | --- | --- |
| 0 | `_initialized` (uint64) + `_initializing` (bool), packed | `UUPSUpgradeable` |
| 1–49 | `__gap` (reserved for future base-contract variables) | `UUPSUpgradeable` |
| 50 | `owner` | `CounterV1` |
| 51 | `number` | `CounterV1` |
| 52 | `totalDecrements` | `CounterV2` (appended) |

`CounterV2` inherits `CounterV1`, so slots 0–51 are identical in both
versions and the new variable lands in the previously unused slot 52. Other
safety measures in this project:

- **Atomic initialization** in the proxy constructor prevents initializer
  front-running.
- **`_disableInitializers()`** in the implementation constructor locks the
  bare implementation; only the proxy can be initialized, exactly once.
- **`onlyProxy`** stops `upgradeToAndCall` from being called directly on the
  implementation contract.
- **`proxiableUUID()` verification** stops the proxy from being pointed at a
  contract that is not UUPS-compatible (which would brick upgradeability).
- **Owner-only `_authorizeUpgrade`** — forgetting this check is the classic
  UUPS vulnerability, since the upgrade function is part of the
  implementation's public surface.

> ⚠️ This is an educational implementation for a bootcamp assignment. It has
> not been audited — do not use it to custody real funds.

## Quick start

### Prerequisites

- [Foundry](https://book.getfoundry.sh/getting-started/installation)

### Build and test

```bash
git clone https://github.com/uzairbaigdev/UUPS-Proxy.git
cd UUPS-Proxy
forge build
forge test -vvv
```

Expected result: **21 tests passed, 0 failed.**

### Deploy locally (Anvil)

```bash
anvil   # in a separate terminal

OWNER_ADDRESS=<YOUR_ADDRESS> forge script \
  script/DeployUUPSProxy.s.sol:DeployUUPSProxy \
  --rpc-url http://127.0.0.1:8545 \
  --private-key <ANVIL_PRIVATE_KEY> \
  --broadcast
```

This deploys `CounterV1`, the `UUPSProxy` initialized with `OWNER_ADDRESS` as
owner, and `CounterV2` ready for the upgrade.

### Deploy to Sepolia

```bash
export SEPOLIA_RPC_URL=<YOUR_RPC_URL>
export PRIVATE_KEY=<YOUR_PRIVATE_KEY>
export OWNER_ADDRESS=<YOUR_ADDRESS>

forge script script/DeployUUPSProxy.s.sol:DeployUUPSProxy \
  --rpc-url sepolia \
  --private-key $PRIVATE_KEY \
  --broadcast
```

### Perform the upgrade (V1 → V2)

The owner calls `upgradeToAndCall` on the **proxy** address:

```bash
cast send <PROXY_ADDRESS> "upgradeToAndCall(address,bytes)" <COUNTER_V2_ADDRESS> 0x \
  --rpc-url sepolia \
  --private-key $PRIVATE_KEY

# Confirm the upgrade took effect:
cast call <PROXY_ADDRESS> "version()(uint256)" --rpc-url sepolia   # -> 2
cast call <PROXY_ADDRESS> "number()(uint256)"  --rpc-url sepolia   # -> unchanged
```

## Tech stack

- **Solidity** 0.8.26
- **Foundry** (Forge build/test, Anvil, deploy scripts)
- **ERC-1822** (UUPS), **ERC-1967** (proxy storage slots)

## License

[MIT](./LICENSE)
