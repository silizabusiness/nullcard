// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {LibClone} from "solady/utils/LibClone.sol";
import {UpgradeableBeacon} from "solady/utils/UpgradeableBeacon.sol";
import {IPortal, IPortalTypes} from "src/flap/IPortal.sol";
import {DirectLaunchVaultFactoryBase} from "src/flap/DirectLaunchVaultFactoryBase.sol";
import {Distribution} from "src/flap/Distribution.sol";
import {VaultDataSchema, FieldDescriptor, FactoryPolicy} from "src/flap/IVaultSchemas.sol";
import {INullcardLauncherCheck} from "src/interfaces/IGroth16Verifiers.sol";
import {NullcardTaxYieldVault} from "src/NullcardTaxYieldVault.sol";

/// @title NullcardVaultFactory
/// @notice Flap Pool Launch pl-v1 DirectLaunchVaultFactory paired with NullcardLauncherFactory.
///         Deploys deterministic ERC1967 Beacon Proxy instances of NullcardTaxYieldVault
///         and refuses any caller not recorded by Flap Portal as a NullcardLauncher.
contract NullcardVaultFactory is DirectLaunchVaultFactoryBase {
    address public immutable beacon;
    address public immutable launcherFactory;
    address public immutable supportedQuoteToken;

    uint16 public constant VAULT_SLOT_BPS = 8000;

    error NotFromLauncherFactory(address launcher);
    error VaultDataLauncherMismatch(address expected, address got);
    error VaultSlotBpsMismatch(uint16 got, uint16 expected);
    error LauncherNotLaunching(address launcher);
    error LauncherNotFunded(uint256 raised, uint256 target);

    event FlapVaultImplementationUpgraded(address implementation);
    event NullcardTaxYieldVaultCreated(address indexed vault, address indexed token, address indexed launcher);

    constructor(address launcherFactory_, address supportedQuoteToken_) {
        if (launcherFactory_ == address(0) || supportedQuoteToken_ == address(0)) revert ZeroAddress();
        launcherFactory = launcherFactory_;
        supportedQuoteToken = supportedQuoteToken_;
        beacon = address(new UpgradeableBeacon(address(this), address(new NullcardTaxYieldVault())));
    }

    /// @inheritdoc DirectLaunchVaultFactoryBase
    function newVault(address token, address creator, uint8 launchKind, bytes calldata launchParams)
        external
        override
        onlyHub
        returns (address vault)
    {
        (IPortalTypes.CreateTaxTokenParams memory p,, bytes memory vaultData) =
            _validateLaunch(token, creator, launchKind, launchParams);

        if (IPortal(_getHub()).getLauncher(creator).launcherFactory != launcherFactory) {
            revert NotFromLauncherFactory(creator);
        }
        if (vaultData.length != 32) revert InvalidVaultData();
        address named = abi.decode(vaultData, (address));
        if (named != creator) revert VaultDataLauncherMismatch(creator, named);

        if (p.quoteToken != supportedQuoteToken) revert UnsupportedQuoteToken(p.quoteToken);
        uint16 slotBps = _vaultSlotBps(p.feeConfigs);
        if (slotBps != VAULT_SLOT_BPS) revert VaultSlotBpsMismatch(slotBps, VAULT_SLOT_BPS);

        INullcardLauncherCheck l = INullcardLauncherCheck(creator);
        if (!l.launching()) revert LauncherNotLaunching(creator);
        if (l.raised() != l.targetRaise()) revert LauncherNotFunded(l.raised(), l.targetRaise());

        vault = LibClone.deployDeterministicERC1967BeaconProxy(beacon, bytes32(uint256(uint160(token))));
        NullcardTaxYieldVault(vault).initialize(
            token,
            creator,
            l.creator(),
            l.quoteToken(),
            l.claimVerifier(),
            l.launchId(),
            l.allocationRoot(),
            l.targetRaise()
        );
        emit NullcardTaxYieldVaultCreated(vault, token, creator);
    }

    function _vaultSlotBps(IPortalTypes.FeeConfig[] memory fees) internal view returns (uint16) {
        for (uint256 i; i < fees.length; ++i) {
            if (fees[i].feeType != IPortalTypes.FeeSlotType.VAULT) continue;
            IPortalTypes.FeeConfigVault memory v = abi.decode(fees[i].configData, (IPortalTypes.FeeConfigVault));
            if (v.vaultFactory == address(this)) return fees[i].bps;
        }
        return 0;
    }

    /// @inheritdoc DirectLaunchVaultFactoryBase
    function vaultDataSchema() public pure override returns (VaultDataSchema memory schema) {
        schema.description =
            "Nullcard Tax-Yield Vault: receives 80% of Flap trading-tax revenue in quoteToken and distributes it privately via Groth16 stealth claims.";
        schema.fields = new FieldDescriptor[](1);
        schema.fields[0] = FieldDescriptor("launcher", "address", "The paired NullcardLauncher address", 0);
    }

    /// @inheritdoc DirectLaunchVaultFactoryBase
    function isQuoteTokenSupported(address quoteToken) public view override returns (bool) {
        return quoteToken == supportedQuoteToken;
    }

    /// @inheritdoc DirectLaunchVaultFactoryBase
    function factorySpecVersion() public pure override returns (string memory) {
        return "pl-v1";
    }

    /// @inheritdoc DirectLaunchVaultFactoryBase
    function tokenCreationPolicies() public view override returns (FactoryPolicy[] memory policies) {
        policies = new FactoryPolicy[](2);
        policies[0] = FactoryPolicy({
            target: "quoteToken",
            operator: "eq",
            value: abi.encode(supportedQuoteToken),
            description: "Supported ERC20 quote token (BSC Testnet USD)."
        });
        policies[1] = FactoryPolicy({
            target: "vaultSlotBps",
            operator: "eq",
            value: abi.encode(uint256(VAULT_SLOT_BPS)),
            description: "VAULT slot must take exactly 80% of trading tax."
        });
    }

    function upgradeVaultImplementation(address newImplementation) external override onlyGuardian {
        UpgradeableBeacon(beacon).upgradeTo(newImplementation);
        emit FlapVaultImplementationUpgraded(newImplementation);
    }

    function beaconImplementation() external view returns (address) {
        return UpgradeableBeacon(beacon).implementation();
    }
}
