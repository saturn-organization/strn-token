# Ethereum STRN upgrade

This project upgrades the existing Ethereum STRN proxy (`0x72934CD27C70F69C55371EE5C744b27A758882E2`)
to the implementation from frozen audit commit `2893157a71a5bc8e1b2fbacc098d2c203d5e6e92`
(removing `seize` and `releaseRecovered`). It deploys one implementation and schedules one
`ProxyAdmin.upgradeAndCall` call through the existing five-day Ethereum timelock
(`0xfD5782E3BFF366601da3973aE30C583dE4F08A67`) with empty initializer data, zero ETH, and a
zero predecessor. The `sSTRN` proxy is untouched.

## Environment & prerequisites

- Run from the repository root on this exact commit with pinned `solc 0.8.36` and initialized
  submodules (`git submodule update --init --recursive`). Because the script verifies exact
  `codehash == keccak256(type(STRN).runtimeCode)`, run `deploy`, `propose`, `status`, and
  `execute` from the same commit and compiler pin.
- Confirm Pashov audit sign-off on `2893157a71a5bc8e1b2fbacc098d2c203d5e6e92` before deploying
  or scheduling.
- Uses the same environment variables as `evm-contracts-monorepo`:
  - `RPC_URL`: Ethereum mainnet RPC
  - `DEPLOYER_PRIVATE_KEY`: funded deployer / open-executor private key (`0x`-prefixed)
  - `SCANNER_API_KEY`: Etherscan API key (used by `deploy` to verify the new implementation)
  - `PROPOSER` (or `ADMIN_TIMELOCK_PROPOSER`): Ethereum Fireblocks proposer (`0x610182581C93687Ca03F4a8E7f124f8cEC616820`)
  - `FIREBLOCKS_CHAIN_ID=1`, `FIREBLOCKS_ASSET_ID=ETH`, `FIREBLOCKS_RPC_URL`: Fireblocks RPC settings
  - `STRN_IMPLEMENTATION`: set after Step 1 to the confirmed deployed implementation address
  - `STRN_UPGRADE_SALT`: optional override (defaults to deterministic `DEFAULT_SALT = keccak256("saturn.strn.upgrade.remove-seizure.2026-12-03")`; only override if re-proposing after a cancellation)

## 1. Deploy and verify the implementation

```sh
make -f script/UpgradeSTRN/Makefile preflight
make -f script/UpgradeSTRN/Makefile deploy-dry-run
make -f script/UpgradeSTRN/Makefile deploy
```

Confirm the creation receipt and Etherscan verification, then export the deployed address:

```sh
export STRN_IMPLEMENTATION=0x...
```

## 2. Propose through Fireblocks

Ensure Fireblocks contract-call policy Rule 03 (`Admin` vault -> `Default Admin Timelock`
`schedule(address,uint256,bytes,bytes32,bytes32,uint256)`) is set to allow approval rather
than `Block`.

```sh
make -f script/UpgradeSTRN/Makefile propose-dry-run
make -f script/UpgradeSTRN/Makefile propose
make -f script/UpgradeSTRN/Makefile status
```

Compare the dry-run destination, inner `upgradeAndCall` calldata, schedule calldata, and
operation ID against the Fireblocks approval request. From the confirmed `CallScheduled`
receipt, match the operation ID to `status` and record the on-chain readiness timestamp in
UTC as the earliest execution ETA.

## 3. Watch during the five-day delay, then execute and verify

Because `EXECUTOR_ROLE` is open (`address(0)`) and `2893157` removes `releaseRecovered()`,
`STRN.recoveredPrincipal()` must remain `0` until execution. Do not call `seize()` on the
live implementation while this operation is pending; if `recoveredPrincipal()` ever became
nonzero, the authorized canceller must cancel the operation via Fireblocks (Rule 06) before
the readiness timestamp.

Once `status` reports `Ready: true`:

```sh
make -f script/UpgradeSTRN/Makefile execute-dry-run
make -f script/UpgradeSTRN/Makefile execute
make -f script/UpgradeSTRN/Makefile status
```

`execute` verifies post-execution that `isOperationDone(id)` is `true` and the proxy's
EIP-1967 implementation slot matches `STRN_IMPLEMENTATION`. Confirm `Done: true` in `status`
and verify on-chain that `seize(address,uint256)` reverts while balances, supply, and `sSTRN`
remain unchanged.
