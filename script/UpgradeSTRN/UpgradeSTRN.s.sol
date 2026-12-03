// SPDX-License-Identifier: MIT
pragma solidity 0.8.36;

import {Script, console2} from "forge-std/Script.sol";
import {TimelockController} from "@openzeppelin/contracts/governance/TimelockController.sol";
import {ProxyAdmin} from "@openzeppelin/contracts/proxy/transparent/ProxyAdmin.sol";
import {ITransparentUpgradeableProxy} from "@openzeppelin/contracts/proxy/transparent/TransparentUpgradeableProxy.sol";
import {STRN} from "../../src/STRN.sol";

abstract contract STRNUpgradeConfig is Script {
    uint256 internal constant DELAY = 5 days;
    bytes32 public constant DEFAULT_SALT = keccak256("saturn.strn.upgrade.remove-seizure.2026-12-03");
    bytes32 internal constant ADMIN_SLOT = bytes32(uint256(keccak256("eip1967.proxy.admin")) - 1);
    bytes32 internal constant IMPLEMENTATION_SLOT = bytes32(uint256(keccak256("eip1967.proxy.implementation")) - 1);

    struct Deployment {
        address proxy;
        address previousImplementation;
        ProxyAdmin admin;
        TimelockController timelock;
    }

    error WrongChain(uint256 chainId);
    error UnexpectedGovernance();
    error UnexpectedImplementation(address expected, address actual);
    error RecoveredPrincipalExists();
    error InvalidSigner();

    function _deployment() internal view virtual returns (Deployment memory) {
        return Deployment({
            proxy: 0x72934CD27C70F69C55371EE5C744b27A758882E2,
            previousImplementation: 0x9F564d9Ef209A792Aa9F56D4d9A623500B9F204C,
            admin: ProxyAdmin(0xce54d6ECA75D35796C369dAE90F50814889f7Ca3),
            timelock: TimelockController(payable(0xfD5782E3BFF366601da3973aE30C583dE4F08A67))
        });
    }

    function _checkGovernance(Deployment memory deployment) internal view {
        if (block.chainid != 1) revert WrongChain(block.chainid);
        TimelockController timelock = deployment.timelock;
        if (
            deployment.proxy.code.length == 0 || address(deployment.admin).code.length == 0
                || address(timelock).code.length == 0
                || _slotAddress(deployment.proxy, ADMIN_SLOT) != address(deployment.admin)
                || deployment.admin.owner() != address(timelock)
                || STRN(deployment.proxy).defaultAdmin() != address(timelock) || timelock.getMinDelay() != DELAY
                || !timelock.hasRole(timelock.EXECUTOR_ROLE(), address(0))
        ) revert UnexpectedGovernance();
    }

    function _checkImplementation(address proxy, address expected) internal view {
        address actual = _slotAddress(proxy, IMPLEMENTATION_SLOT);
        if (actual != expected || actual.code.length == 0) revert UnexpectedImplementation(expected, actual);
    }

    function _checkBeforeUpgrade(Deployment memory deployment) internal view {
        _checkGovernance(deployment);
        _checkImplementation(deployment.proxy, deployment.previousImplementation);
        if (STRN(deployment.proxy).recoveredPrincipal() != 0) revert RecoveredPrincipalExists();
    }

    function _salt() internal view returns (bytes32) {
        return vm.envOr("STRN_UPGRADE_SALT", DEFAULT_SALT);
    }

    function _proposer() internal view returns (address proposer) {
        proposer = vm.envOr("PROPOSER", address(0));
        if (proposer == address(0)) proposer = vm.envAddress("ADMIN_TIMELOCK_PROPOSER");
    }

    function _slotAddress(address proxy, bytes32 slot) private view returns (address) {
        return address(uint160(uint256(vm.load(proxy, slot))));
    }
}

contract DeploySTRNUpgrade is STRNUpgradeConfig {
    function preflight() public view {
        Deployment memory deployment = _deployment();
        _checkBeforeUpgrade(deployment);
        console2.log("STRN proxy:", deployment.proxy);
        console2.log("Current implementation:", deployment.previousImplementation);
        console2.log("ProxyAdmin:", address(deployment.admin));
        console2.log("Timelock:", address(deployment.timelock));
        console2.log("Delay in seconds:", DELAY);
        console2.log("Default salt:");
        console2.logBytes32(DEFAULT_SALT);
    }

    function run() external returns (address implementation) {
        uint256 deployerKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        preflight();
        vm.broadcast(deployerKey);
        implementation = address(new STRN());
        _logDeployment(implementation);
    }

    function run(address deployer) external returns (address implementation) {
        if (deployer == address(0)) revert InvalidSigner();
        preflight();
        vm.broadcast(deployer);
        implementation = address(new STRN());
        _logDeployment(implementation);
    }

    function _logDeployment(address implementation) private view {
        console2.log("Implementation:", implementation);
        console2.log("Runtime code hash:");
        console2.logBytes32(implementation.codehash);
    }
}

contract STRNUpgrade is STRNUpgradeConfig {
    error InvalidCandidate(address candidate);
    error InvalidSalt();
    error OperationAlreadyExists(bytes32 id);
    error OperationNotReady(bytes32 id, uint256 timestamp);
    error OperationNotDone(bytes32 id);

    function propose() external returns (bytes32 id) {
        return propose(vm.envAddress("STRN_IMPLEMENTATION"), _salt(), _proposer());
    }

    function propose(address implementation, bytes32 salt, address proposer) public returns (bytes32 id) {
        Deployment memory deployment = _deployment();
        _checkBeforeUpgrade(deployment);
        TimelockController timelock = deployment.timelock;
        if (proposer == address(0) || !timelock.hasRole(timelock.PROPOSER_ROLE(), proposer)) revert InvalidSigner();
        bytes memory data;
        (id, data) = _operation(deployment, implementation, salt);
        if (timelock.isOperation(id)) revert OperationAlreadyExists(id);

        console2.log("Fireblocks destination (Timelock):", address(timelock));
        console2.log("ProxyAdmin:", address(deployment.admin));
        console2.log("STRN proxy:", deployment.proxy);
        console2.log("New implementation:", implementation);
        console2.log("Salt:");
        console2.logBytes32(salt);
        console2.log("Inner upgradeAndCall calldata:");
        console2.logBytes(data);
        console2.log("Timelock schedule calldata:");
        console2.logBytes(
            abi.encodeCall(timelock.schedule, (address(deployment.admin), 0, data, bytes32(0), salt, DELAY))
        );
        console2.log("Operation ID:");
        console2.logBytes32(id);

        vm.broadcast(proposer);
        timelock.schedule(address(deployment.admin), 0, data, bytes32(0), salt, DELAY);

        console2.log("Executable after (unix):", timelock.getTimestamp(id));
    }

    function execute() external returns (bytes32 id) {
        uint256 executorKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        address implementation = vm.envAddress("STRN_IMPLEMENTATION");
        bytes32 salt = _salt();
        Deployment memory deployment = _deployment();
        bytes memory data;
        (id, data) = _prepareExecute(deployment, implementation, salt);

        vm.broadcast(executorKey);
        deployment.timelock.execute(address(deployment.admin), 0, data, bytes32(0), salt);

        _verifyExecuted(deployment, implementation, id);
    }

    function execute(address implementation, bytes32 salt, address executor) public returns (bytes32 id) {
        if (executor == address(0)) revert InvalidSigner();
        Deployment memory deployment = _deployment();
        bytes memory data;
        (id, data) = _prepareExecute(deployment, implementation, salt);

        vm.broadcast(executor);
        deployment.timelock.execute(address(deployment.admin), 0, data, bytes32(0), salt);

        _verifyExecuted(deployment, implementation, id);
    }

    function status() external view returns (bytes32 id, uint256 readyAt, bool done) {
        return status(vm.envAddress("STRN_IMPLEMENTATION"), _salt());
    }

    /// @notice Reads chain state. Use the scheduled timestamp only after confirming the scheduling receipt.
    function status(address implementation, bytes32 salt) public view returns (bytes32 id, uint256 readyAt, bool done) {
        Deployment memory deployment = _deployment();
        _checkGovernance(deployment);
        (id,) = _operation(deployment, implementation, salt);
        TimelockController timelock = deployment.timelock;
        done = timelock.isOperationDone(id);
        _checkImplementation(deployment.proxy, done ? implementation : deployment.previousImplementation);
        if (!done && timelock.isOperation(id)) readyAt = timelock.getTimestamp(id);
        console2.log("Operation ID:");
        console2.logBytes32(id);
        console2.log("Salt:");
        console2.logBytes32(salt);
        console2.log("Ready timestamp (0 if unscheduled or done):", readyAt);
        console2.log("Ready:", timelock.isOperationReady(id));
        console2.log("Done:", done);
    }

    function _prepareExecute(Deployment memory deployment, address implementation, bytes32 salt)
        private
        view
        returns (bytes32 id, bytes memory data)
    {
        _checkBeforeUpgrade(deployment);
        (id, data) = _operation(deployment, implementation, salt);
        TimelockController timelock = deployment.timelock;
        if (!timelock.isOperationReady(id)) revert OperationNotReady(id, timelock.getTimestamp(id));
        console2.log("Operation ID:");
        console2.logBytes32(id);
    }

    function _verifyExecuted(Deployment memory deployment, address implementation, bytes32 id) private view {
        if (!deployment.timelock.isOperationDone(id)) revert OperationNotDone(id);
        _checkImplementation(deployment.proxy, implementation);
        console2.log("Executed STRN upgrade to implementation:", implementation);
    }

    function _operation(Deployment memory deployment, address implementation, bytes32 salt)
        private
        view
        returns (bytes32 id, bytes memory data)
    {
        if (salt == bytes32(0)) revert InvalidSalt();
        if (
            implementation == deployment.previousImplementation
                || implementation.codehash != keccak256(type(STRN).runtimeCode)
        ) revert InvalidCandidate(implementation);
        data = abi.encodeCall(
            deployment.admin.upgradeAndCall, (ITransparentUpgradeableProxy(deployment.proxy), implementation, bytes(""))
        );
        id = deployment.timelock.hashOperation(address(deployment.admin), 0, data, bytes32(0), salt);
    }
}
