# STRN and sSTRN

Production smart contracts for **STRN** (Saturn's fixed-supply ERC-20 governance token) and **sSTRN** (the companion nontransferable staking receipt contract), audited by Pashov Audit Group and deployed on Ethereum mainnet.

## Deployed contracts (Ethereum mainnet)

| Component              | Address                                      | Notes                                                          |
| ---------------------- | -------------------------------------------- | -------------------------------------------------------------- |
| `STRN` proxy           | `0x72934CD27C70F69C55371EE5C744b27A758882E2` | TransparentUpgradeableProxy (live)                             |
| `STRN` implementation  | `0xfe039E12c510da47190a920c1b9F539854c4544D` | Seizure-removed implementation (audited at `2893157`)          |
| `STRN` ProxyAdmin      | `0xce54d6ECA75D35796C369dAE90F50814889f7Ca3` | Owned by 5-day Timelock                                        |
| 5-day Timelock         | `0xfD5782E3BFF366601da3973aE30C583dE4F08A67` | `DEFAULT_ADMIN_ROLE` and `ProxyAdmin` owner (`432,000s` delay) |
| `sSTRN` proxy          | `0xeb3d647ab9334e2f9d4e1d929bdaa0bdc0eb6096` | Deployed; currently inactive (`totalSupply == 0`)              |
| `sSTRN` implementation | `0x5f158cc30c657e403d449f8c6dfef86ce6f03a65` | Audited at `f100437`                                           |
| `sSTRN` ProxyAdmin     | `0x58d5276119259351e1450b956a1d14c64adf0802` | Owned by 5-day Timelock                                        |

## Audits

Both the initial `STRN` + `sSTRN` implementation and the December 2026 liquid-`STRN` seizure-removal upgrade have been independently audited by **Pashov Audit Group** with **0 Critical, 0 High, and 0 Medium** findings:

- [Pashov Audit Group — STRN & sSTRN Security Review (September 2026)](audits/Pashov-STRN-security-review-2026-09-29.pdf) — reviewed commit `f10043709beb17ba324de4e6e7cde31bf0aca978` (0 Critical, 0 High, 0 Medium, 0 Low, 2 Info)
- [Pashov Audit Group — STRN Seizure Removal Security Review (December 2026)](audits/Pashov-STRN-seizure-removal-security-review-2026-12-03.pdf) — reviewed commit `2893157a71a5bc8e1b2fbacc098d2c203d5e6e92` (0 Critical, 0 High, 0 Medium, 2 Low pre-existing/out-of-scope, 4 Info)

See [audits/README.md](audits/README.md) and Saturn's [Transparency and Audits](https://saturncredit.gitbook.io/saturn-docs/operations-and-governance/transparency-and-audits) documentation for full scope, commit references, and dispositions.

## Overview

- **`src/STRN.sol`:** Fixed 1 billion `STRN`, 18 decimals, one-time initialization, ERC-20 with timestamp `ERC20Votes` delegation, pause, blacklist, and protected staking custody. It has no operational mint/burn, no liquid seizure or recovery transfer path (`seize` and `releaseRecovered` were removed in the December 2026 upgrade while preserving ERC-7201 storage layout verbatim), and no Governor or bridge. Administration and `ProxyAdmin` ownership belong to the five-day timelock.
- **`src/StakedSTRN.sol`:** Companion 1:1 locked-principal receipt (`sSTRN`) with explicit renewal, timestamp delegation/checkpoints, non-voting recovery custody with separately authorized release, and an active-stake fee-discount getter (`ISTRNDiscount`). Deployed on Ethereum mainnet and currently inactive (`totalSupply == 0`, staking custody protection disabled) pending staking activation.

Start with [the STRN spec](docs/SPEC.md), [security and privileged powers](docs/SECURITY.md), [audit scope](docs/AUDIT_SCOPE.md), [verification / evidence packaging](docs/VERIFICATION.md), and the [Ethereum upgrade runbook](script/UpgradeSTRN/README.md). For staking, see [the staking spec](docs/SSTRN_SPEC.md), [staking security](docs/SSTRN_SECURITY.md), and [staking deployment/integration guidance](docs/SSTRN_DEPLOYMENT.md). Seasonal distributions, product cap enforcement, and external governance/sUSDat integration remain separate; see [external integration requirements](docs/INTEGRATION_REQUIREMENTS.md).

## Verification

```sh
git submodule update --init
npm ci --ignore-scripts
# Install Foundry 1.8.1 and Solidity 0.8.36; make the pinned solc available on PATH.
STRN_SOLC="$(command -v solc)" ./scripts/verify.sh
```

Committed gas snapshots are read-only during tests and verification. `python3 scripts/check-gas.py` compares freshly generated temporary snapshots against the complete committed baseline, including filenames, measurement names and values. Run `python3 scripts/test-gas-verification.py` to exercise the regression guard. Use `./scripts/update-gas.sh` only for an intentional baseline update, then review `git diff -- snapshots/`.
