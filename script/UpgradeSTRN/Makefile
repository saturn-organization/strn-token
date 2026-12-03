export RPC_URL PROPOSER ADMIN_TIMELOCK_PROPOSER DEPLOYER_PRIVATE_KEY SCANNER_API_KEY
export STRN_IMPLEMENTATION STRN_UPGRADE_SALT
export FIREBLOCKS_CHAIN_ID FIREBLOCKS_ASSET_ID FIREBLOCKS_RPC_URL

SCRIPT := script/UpgradeSTRN/UpgradeSTRN.s.sol
DEPLOY := $(SCRIPT):DeploySTRNUpgrade
UPGRADE := $(SCRIPT):STRNUpgrade
PROPOSER_ADDR := $(if $(PROPOSER),$(PROPOSER),$(ADMIN_TIMELOCK_PROPOSER))

.PHONY: preflight deploy-dry-run deploy deploy-no-verify propose-dry-run propose status execute-dry-run execute
.PHONY: require-rpc require-deployer require-scanner require-implementation require-proposer require-fireblocks

preflight: require-rpc
	@forge script $(DEPLOY) --sig 'preflight()' --rpc-url "$$RPC_URL"

deploy-dry-run: require-rpc require-deployer
	@forge script $(DEPLOY) --sig 'run()' --rpc-url "$$RPC_URL" -vvvv

deploy: require-rpc require-deployer require-scanner
	@forge script $(DEPLOY) --sig 'run()' --rpc-url "$$RPC_URL" \
		--broadcast --verify --etherscan-api-key "$$SCANNER_API_KEY" --slow -vvvv

deploy-no-verify: require-rpc require-deployer
	@forge script $(DEPLOY) --sig 'run()' --rpc-url "$$RPC_URL" --broadcast --slow -vvvv

propose-dry-run: require-rpc require-implementation require-proposer
	@forge script $(UPGRADE) --sig 'propose()' --rpc-url "$$RPC_URL" --sender "$(PROPOSER_ADDR)" -vvvv

propose: require-implementation require-proposer require-fireblocks
	@npx @fireblocks/fireblocks-json-rpc --http -- forge script $(UPGRADE) --sig 'propose()' \
		--sender "$(PROPOSER_ADDR)" --slow --broadcast --unlocked --rpc-url {}

status: require-rpc require-implementation
	@forge script $(UPGRADE) --sig 'status()' --rpc-url "$$RPC_URL"

execute-dry-run: require-rpc require-implementation require-deployer
	@forge script $(UPGRADE) --sig 'execute()' --rpc-url "$$RPC_URL" -vvvv

execute: require-rpc require-implementation require-deployer
	@forge script $(UPGRADE) --sig 'execute()' --rpc-url "$$RPC_URL" --broadcast --slow -vvvv

require-rpc:
	@test -n "$$RPC_URL" || { echo 'Set RPC_URL to an Ethereum mainnet RPC' >&2; exit 1; }

require-deployer:
	@test -n "$$DEPLOYER_PRIVATE_KEY" || { echo 'Set DEPLOYER_PRIVATE_KEY to the funded deployer/executor key' >&2; exit 1; }

require-scanner:
	@test -n "$$SCANNER_API_KEY" || { echo 'Set SCANNER_API_KEY for Etherscan verification (or run deploy-no-verify)' >&2; exit 1; }

require-implementation:
	@test -n "$$STRN_IMPLEMENTATION" || { echo 'Set STRN_IMPLEMENTATION to the confirmed implementation address' >&2; exit 1; }

require-proposer:
	@test -n "$(PROPOSER_ADDR)" || { echo 'Set PROPOSER (or ADMIN_TIMELOCK_PROPOSER) to the Ethereum Fireblocks proposer' >&2; exit 1; }

require-fireblocks:
	@test "$$FIREBLOCKS_CHAIN_ID" = "1" || { echo 'FIREBLOCKS_CHAIN_ID must be 1' >&2; exit 1; }
	@test "$$FIREBLOCKS_ASSET_ID" = "ETH" || { echo 'FIREBLOCKS_ASSET_ID must be ETH' >&2; exit 1; }
	@test -n "$$FIREBLOCKS_RPC_URL" || { echo 'Set FIREBLOCKS_RPC_URL to an Ethereum mainnet RPC' >&2; exit 1; }
