export RPC_URL PROPOSER ADMIN_TIMELOCK_PROPOSER
export STRN_IMPLEMENTATION STRN_UPGRADE_SALT
export FIREBLOCKS_CHAIN_ID FIREBLOCKS_ASSET_ID FIREBLOCKS_RPC_URL

deploy-dry-run deploy deploy-no-verify execute-dry-run execute require-deployer: export DEPLOYER_PRIVATE_KEY
deploy require-scanner: export SCANNER_API_KEY

SCRIPT := script/UpgradeSTRN/UpgradeSTRN.s.sol
DEPLOY := $(SCRIPT):DeploySTRNUpgrade
UPGRADE := $(SCRIPT):STRNUpgrade
FIREBLOCKS_JSON_RPC_VERSION := 0.2.6
FIREBLOCKS_JSON_RPC ?= npx --yes @fireblocks/fireblocks-json-rpc@$(FIREBLOCKS_JSON_RPC_VERSION)

.PHONY: preflight deploy-dry-run deploy deploy-no-verify propose-dry-run propose status execute-dry-run execute
.PHONY: require-rpc require-deployer require-scanner require-implementation require-proposer require-fireblocks

preflight: require-rpc
	@env -u DEPLOYER_PRIVATE_KEY -u SCANNER_API_KEY ETH_RPC_URL="$$RPC_URL" \
		forge script $(DEPLOY) --sig 'preflight()'

deploy-dry-run: require-rpc require-deployer
	@env -u SCANNER_API_KEY ETH_RPC_URL="$$RPC_URL" \
		forge script $(DEPLOY) --sig 'run()' -vv

deploy: require-rpc require-deployer require-scanner
	@ETH_RPC_URL="$$RPC_URL" ETHERSCAN_API_KEY="$$SCANNER_API_KEY" \
		forge script $(DEPLOY) --sig 'run()' --broadcast --verify --slow -vv

deploy-no-verify: require-rpc require-deployer
	@env -u SCANNER_API_KEY ETH_RPC_URL="$$RPC_URL" \
		forge script $(DEPLOY) --sig 'run()' --broadcast --slow -vv

propose-dry-run: require-rpc require-implementation require-proposer
	@proposer="$${PROPOSER:-$$ADMIN_TIMELOCK_PROPOSER}"; \
	env -u DEPLOYER_PRIVATE_KEY -u SCANNER_API_KEY ETH_RPC_URL="$$RPC_URL" \
		forge script $(UPGRADE) --sig 'propose()' --sender "$$proposer" -vv

propose: require-implementation require-proposer require-fireblocks
	@proposer="$${PROPOSER:-$$ADMIN_TIMELOCK_PROPOSER}"; \
	env -u DEPLOYER_PRIVATE_KEY -u SCANNER_API_KEY \
		$(FIREBLOCKS_JSON_RPC) --http -- forge script $(UPGRADE) --sig 'propose()' \
			--sender "$$proposer" --slow --broadcast --unlocked --rpc-url {}

status: require-rpc require-implementation
	@env -u DEPLOYER_PRIVATE_KEY -u SCANNER_API_KEY ETH_RPC_URL="$$RPC_URL" \
		forge script $(UPGRADE) --sig 'status()'

execute-dry-run: require-rpc require-implementation require-deployer
	@env -u SCANNER_API_KEY ETH_RPC_URL="$$RPC_URL" \
		forge script $(UPGRADE) --sig 'execute()' -vv

execute: require-rpc require-implementation require-deployer
	@env -u SCANNER_API_KEY ETH_RPC_URL="$$RPC_URL" \
		forge script $(UPGRADE) --sig 'execute()' --broadcast --slow -vv

require-rpc:
	@test -n "$$RPC_URL" || { echo 'Set RPC_URL to an Ethereum mainnet RPC' >&2; exit 1; }

require-deployer:
	@test -n "$$DEPLOYER_PRIVATE_KEY" || { echo 'Set DEPLOYER_PRIVATE_KEY to the funded deployer/executor key' >&2; exit 1; }

require-scanner:
	@test -n "$$SCANNER_API_KEY" || { echo 'Set SCANNER_API_KEY for Etherscan verification (or run deploy-no-verify)' >&2; exit 1; }

require-implementation:
	@printf '%s\n' "$$STRN_IMPLEMENTATION" | grep -Eq '^0x[0-9a-fA-F]{40}$$' || { echo 'Set STRN_IMPLEMENTATION to the confirmed 0x-prefixed implementation address' >&2; exit 1; }

require-proposer:
	@proposer="$${PROPOSER:-$$ADMIN_TIMELOCK_PROPOSER}"; \
	printf '%s\n' "$$proposer" | grep -Eq '^0x[0-9a-fA-F]{40}$$' || { echo 'Set PROPOSER (or ADMIN_TIMELOCK_PROPOSER) to a valid 0x-prefixed Ethereum Fireblocks proposer address' >&2; exit 1; }

require-fireblocks:
	@test "$$FIREBLOCKS_CHAIN_ID" = "1" || { echo 'FIREBLOCKS_CHAIN_ID must be 1' >&2; exit 1; }
	@test "$$FIREBLOCKS_ASSET_ID" = "ETH" || { echo 'FIREBLOCKS_ASSET_ID must be ETH' >&2; exit 1; }
	@test -n "$$FIREBLOCKS_RPC_URL" || { echo 'Set FIREBLOCKS_RPC_URL to an Ethereum mainnet RPC' >&2; exit 1; }
