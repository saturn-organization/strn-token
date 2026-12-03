// SPDX-License-Identifier: MIT
pragma solidity 0.8.36;

import {Test} from "forge-std/Test.sol";
import {TimelockController} from "@openzeppelin/contracts/governance/TimelockController.sol";
import {ProxyAdmin} from "@openzeppelin/contracts/proxy/transparent/ProxyAdmin.sol";
import {ITransparentUpgradeableProxy} from "@openzeppelin/contracts/proxy/transparent/TransparentUpgradeableProxy.sol";
import {STRN} from "../src/STRN.sol";
import {StakedSTRN} from "../src/StakedSTRN.sol";
import {DeploySTRNUpgrade, STRNUpgrade, STRNUpgradeConfig} from "../script/UpgradeSTRN/UpgradeSTRN.s.sol";
import {STRNTimelockFixture} from "./STRNTimelock.t.sol";
import {STRNV2} from "./fixtures/STRNV2.sol";

contract STRNUpgradeHarness is STRNUpgrade {
    Deployment private fixture;

    constructor(address proxy, address previousImplementation, ProxyAdmin admin, TimelockController timelock) {
        fixture = Deployment(proxy, previousImplementation, admin, timelock);
    }

    function _deployment() internal view override returns (Deployment memory) {
        return fixture;
    }
}

contract STRNUpgradeScriptTest is STRNTimelockFixture {
    bytes32 private constant IMPLEMENTATION_SLOT = bytes32(uint256(keccak256("eip1967.proxy.implementation")) - 1);

    STRNUpgrade private upgrade;
    address private candidate;

    function setUp() public override {
        super.setUp();
        vm.chainId(1);
        address previous = address(uint160(uint256(vm.load(address(token), IMPLEMENTATION_SLOT))));
        upgrade = new STRNUpgradeHarness(address(token), previous, proxyAdmin, timelock);
        candidate = address(new STRN());
    }

    function testProposalAndExecutionUseTheSameSingleOperation() public {
        bytes32 salt = upgrade.DEFAULT_SALT();
        bytes memory data = abi.encodeCall(
            ProxyAdmin.upgradeAndCall, (ITransparentUpgradeableProxy(address(token)), candidate, bytes(""))
        );
        bytes32 expectedId = timelock.hashOperation(address(proxyAdmin), 0, data, bytes32(0), salt);
        uint256 unlockTime = vm.getBlockTimestamp() + 5 days;
        assertEq(upgrade.propose(candidate, salt, proposer), expectedId);
        (bytes32 id, uint256 readyAt, bool done) = upgrade.status(candidate, salt);
        assertEq(id, expectedId);
        assertEq(readyAt, unlockTime);
        assertFalse(done);

        vm.expectRevert(abi.encodeWithSelector(STRNUpgrade.OperationAlreadyExists.selector, id));
        upgrade.propose(candidate, salt, proposer);
        vm.warp(unlockTime - 1);
        vm.expectRevert(abi.encodeWithSelector(STRNUpgrade.OperationNotReady.selector, id, unlockTime));
        upgrade.execute(candidate, salt, treasury);

        vm.warp(unlockTime);
        assertEq(upgrade.execute(candidate, salt, treasury), expectedId);
        (id,, done) = upgrade.status(candidate, salt);
        assertEq(id, expectedId);
        assertTrue(done);
        assertEq(address(uint160(uint256(vm.load(address(token), IMPLEMENTATION_SLOT)))), candidate);
        assertEq(token.balanceOf(treasury), token.INITIAL_SUPPLY());
    }

    function testProposalRejectsWrongChainUnauthorizedProposerAndUnexpectedRuntime() public {
        bytes32 salt = upgrade.DEFAULT_SALT();
        vm.chainId(56);
        vm.expectRevert(abi.encodeWithSelector(STRNUpgradeConfig.WrongChain.selector, 56));
        upgrade.propose(candidate, salt, proposer);
        vm.chainId(1);

        vm.expectRevert(STRNUpgradeConfig.InvalidSigner.selector);
        upgrade.propose(candidate, salt, treasury);
        vm.expectRevert(STRNUpgrade.InvalidSalt.selector);
        upgrade.propose(candidate, bytes32(0), proposer);
        address differentCode = address(new STRNV2());
        vm.expectRevert(abi.encodeWithSelector(STRNUpgrade.InvalidCandidate.selector, differentCode));
        upgrade.propose(differentCode, salt, proposer);
    }
}

contract STRNUpgradeScriptForkTest is Test {
    uint256 private constant FORK_BLOCK = 26_540_092;
    bytes32 private constant IMPLEMENTATION_SLOT = bytes32(uint256(keccak256("eip1967.proxy.implementation")) - 1);
    address private constant TOKEN = 0x72934CD27C70F69C55371EE5C744b27A758882E2;
    address private constant STAKING = 0xEb3d647Ab9334e2F9d4e1D929bDAa0bDC0eB6096;
    address private constant TIMELOCK = 0xfD5782E3BFF366601da3973aE30C583dE4F08A67;
    address private constant PROPOSER = 0x610182581C93687Ca03F4a8E7f124f8cEC616820;
    address private constant SEIZER = 0x452E74f3B6a52daCdB5B6568857Dd181df378ccb;
    address private constant BLACKLISTER = 0x10D59F776db12b4B271b2609CB8b7Ddd0A82703B;
    address private constant TREASURY = 0xD889c65B7c7338940Eb9d70a6AA725ee6225e7c5;

    function testForkUpgradePreservesTokenAndStakingState() public {
        string memory rpc = vm.envOr("STRN_ETHEREUM_RPC_URL", string(""));
        if (bytes(rpc).length == 0) {
            vm.skip(true, "STRN_ETHEREUM_RPC_URL is required for the mainnet fork");
            return;
        }
        vm.createSelectFork(rpc, FORK_BLOCK);
        STRN token = STRN(TOKEN);
        StakedSTRN staking = StakedSTRN(STAKING);
        uint256 supply = token.totalSupply();
        uint256 treasuryBalance = token.balanceOf(TREASURY);
        uint256 allowance = token.allowance(TREASURY, STAKING);
        uint256 stakingBalance = token.balanceOf(STAKING);
        uint256 liability = staking.principalLiability();
        bytes32 stakingImplementation = vm.load(STAKING, IMPLEMENTATION_SLOT);

        address operator = makeAddr("script fork operator");
        vm.deal(operator, 1 ether);
        address implementation = new DeploySTRNUpgrade().run(operator);
        STRNUpgrade upgrade = new STRNUpgrade();
        bytes32 salt = upgrade.DEFAULT_SALT();
        uint256 expectedReadyAt = vm.getBlockTimestamp() + 5 days;
        bytes32 id = upgrade.propose(implementation, salt, PROPOSER);
        (bytes32 actualId, uint256 readyAt, bool done) = upgrade.status(implementation, salt);
        assertEq(actualId, id);
        assertEq(readyAt, expectedReadyAt);
        assertFalse(done);
        vm.warp(readyAt);
        assertEq(upgrade.execute(implementation, salt, operator), id);
        (,, done) = upgrade.status(implementation, salt);
        assertTrue(done);

        assertEq(token.totalSupply(), supply);
        assertEq(token.balanceOf(TREASURY), treasuryBalance);
        assertEq(token.allowance(TREASURY, STAKING), allowance);
        assertEq(token.balanceOf(STAKING), stakingBalance);
        assertEq(staking.principalLiability(), liability);
        assertEq(vm.load(STAKING, IMPLEMENTATION_SLOT), stakingImplementation);

        _assertPostUpgradeBehavior(token);
    }

    function _assertPostUpgradeBehavior(STRN token) private {
        address holder = makeAddr("post upgrade holder");
        vm.prank(TREASURY);
        token.transfer(holder, 100_000 ether);
        assertEq(token.balanceOf(holder), 100_000 ether);

        vm.prank(BLACKLISTER);
        token.setBlacklisted(holder, true);
        vm.prank(holder);
        vm.expectRevert(abi.encodeWithSelector(STRN.AccountBlacklisted.selector, holder));
        token.transfer(TREASURY, 1 ether);

        bytes memory seizeCall = abi.encodeWithSignature("seize(address,uint256)", holder, 1 ether);
        bytes memory releaseCall =
            abi.encodeWithSignature("releaseRecovered(address,address,uint256)", holder, TREASURY, 1 ether);
        vm.prank(SEIZER);
        (bool ok, bytes memory ret) = TOKEN.call(seizeCall);
        assertFalse(ok);
        assertEq(ret.length, 0);

        vm.prank(TIMELOCK);
        (ok, ret) = TOKEN.call(seizeCall);
        assertFalse(ok);
        assertEq(ret.length, 0);

        vm.prank(TIMELOCK);
        (ok, ret) = TOKEN.call(releaseCall);
        assertFalse(ok);
        assertEq(ret.length, 0);

        vm.prank(BLACKLISTER);
        token.setBlacklisted(holder, false);
        vm.prank(holder);
        token.transfer(TREASURY, 100_000 ether);
        assertEq(token.balanceOf(holder), 0);
        assertEq(token.recoveredPrincipal(), 0);
    }
}
