// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {LibClone} from "solady/utils/LibClone.sol";
import {UpgradeableBeacon} from "solady/utils/UpgradeableBeacon.sol";
import {LauncherFactoryBase} from "src/flap/LauncherFactoryBase.sol";
import {LauncherDataSchema, FieldDescriptor} from "src/flap/IVaultSchemas.sol";
import {NullcardLauncher, NullcardConfig} from "src/NullcardLauncher.sol";

/// @title NullcardLauncherFactory
/// @notice Flap Pool Launch lf-v1 LauncherFactory for NullcardLauncher.
///         Pairs strictly with a single NullcardVaultFactory (set once via setPairedVaultFactory
///         or constructor pattern; here we allow immutable hub/guardian + one-time vaultFactory pairing
///         to cleanly break the circular immutable dependency between LauncherFactory and VaultFactory).
contract NullcardLauncherFactory is LauncherFactoryBase {
    address public immutable hub;
    address public immutable guardian;
    address public immutable beacon;
    address public immutable deployer;

    address public pairedVaultFactory;

    uint256 public constant MAX_SALE_DURATION = 30 days;
    uint8 public constant MAX_TRANCHES = 24;

    error ZeroAddress();
    error NotDeployer();
    error AlreadyPaired();
    error WrongVaultFactory(address got, address expected);
    error InvalidData();
    error EmptyField();
    error DurationOutOfRange();
    error InvalidTrancheCount();

    event PairedVaultFactorySet(address indexed vaultFactory);
    event NullcardLauncherCreated(address indexed launcher, address indexed creator, bytes32 launchSalt, uint256 launchId);
    event FlapLauncherImplementationUpgraded(address implementation);

    constructor(address hub_, address guardian_) {
        if (hub_ == address(0) || guardian_ == address(0)) revert ZeroAddress();
        hub = hub_;
        guardian = guardian_;
        deployer = msg.sender;
        beacon = address(new UpgradeableBeacon(address(this), address(new NullcardLauncher())));
    }

    /// @notice One-time pairing with the deployed NullcardVaultFactory.
    function setPairedVaultFactory(address vaultFactory_) external {
        if (msg.sender != deployer) revert NotDeployer();
        if (pairedVaultFactory != address(0)) revert AlreadyPaired();
        if (vaultFactory_ == address(0)) revert ZeroAddress();
        pairedVaultFactory = vaultFactory_;
        emit PairedVaultFactorySet(vaultFactory_);
    }

    function _getHub() internal view override returns (address) {
        return hub;
    }

    function _getGuardian() internal view override returns (address) {
        return guardian;
    }

    function _newLauncher(address creator, bytes calldata data) internal override returns (address launcher) {
        NullcardConfig memory c = abi.decode(data, (NullcardConfig));
        if (keccak256(abi.encode(c)) != keccak256(data)) revert InvalidData();

        if (c.vaultFactory != pairedVaultFactory || pairedVaultFactory == address(0)) {
            revert WrongVaultFactory(c.vaultFactory, pairedVaultFactory);
        }
        if (bytes(c.name).length == 0 || bytes(c.symbol).length == 0 || c.salt == bytes32(0)) revert EmptyField();
        if (c.saleDuration == 0 || c.saleDuration > MAX_SALE_DURATION) revert DurationOutOfRange();
        if (c.trancheCount == 0 || c.trancheCount > MAX_TRANCHES) revert InvalidTrancheCount();

        launcher = LibClone.deployDeterministicERC1967BeaconProxy(beacon, c.salt);
        NullcardLauncher(launcher).initialize{value: msg.value}(hub, creator, c);
        emit NullcardLauncherCreated(launcher, creator, c.salt, c.launchId);
    }

    function upgradeVaultImplementation(address newImplementation) external override onlyGuardian {
        UpgradeableBeacon(beacon).upgradeTo(newImplementation);
        emit FlapLauncherImplementationUpgraded(newImplementation);
    }

    function beaconImplementation() external view returns (address) {
        return UpgradeableBeacon(beacon).implementation();
    }

    function launcherDataSchema() external pure override returns (LauncherDataSchema memory schema) {
        schema.description =
            "Nullcard ZK Anonymous-Credential Fair Launch: 1 credential = 1 uniform ticket verified via Groth16, launching on Flap Portal with private nullifier vesting and tax-yield stealth claims.";
        FieldDescriptor[] memory f = new FieldDescriptor[](10);
        f[0] = FieldDescriptor("name", "string", "Token name", 0);
        f[1] = FieldDescriptor("symbol", "string", "Token symbol", 0);
        f[2] = FieldDescriptor("meta", "string", "Metadata URI", 0);
        f[3] = FieldDescriptor("salt", "bytes32", "Vanity-mined launch salt (...7777)", 0);
        f[4] = FieldDescriptor("launchId", "uint256", "Domain-separated launch ID (< BN254 scalar field)", 0);
        f[5] = FieldDescriptor("credentialRoot", "uint256", "Poseidon Merkle root of approved credentials", 0);
        f[6] = FieldDescriptor("ticketAmount", "uint256", "Uniform ticket size in quoteToken", 18);
        f[7] = FieldDescriptor("maxTickets", "uint256", "Maximum anonymous tickets", 0);
        f[8] = FieldDescriptor("saleDuration", "uint256", "Entry window in seconds", 0);
        f[9] = FieldDescriptor("cliffDuration", "uint256", "Vesting cliff in seconds", 0);
        schema.fields = f;
    }
}
