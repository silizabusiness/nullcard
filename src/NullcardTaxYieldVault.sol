// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Initializable} from "@openzeppelin-contracts-upgradeable/proxy/utils/Initializable.sol";
import {IERC20} from "@openzeppelin/token/ERC20/IERC20.sol";
import {Strings} from "@openzeppelin/utils/Strings.sol";
import {SafeTransferLib} from "solady/utils/SafeTransferLib.sol";
import {DirectLaunchVaultBase} from "src/flap/DirectLaunchVaultBase.sol";
import {VaultUISchema, VaultMethodSchema, FieldDescriptor} from "src/flap/IVaultSchemas.sol";
import {IClaimGroth16Verifier} from "src/interfaces/IGroth16Verifiers.sol";

/// @title NullcardTaxYieldVault
/// @notice Flap Pool Launch pl-v1 DirectLaunchVault that receives trading-tax revenue in
///         quoteToken (BSC Testnet USD) and lets anonymous launch participants claim their
///         pro-rata share per epoch to fresh unlinked stealth addresses using Groth16 proofs
///         (stealth_claim.circom, vaultDomain = 1).
contract NullcardTaxYieldVault is DirectLaunchVaultBase, Initializable {
    using SafeTransferLib for address;
    using Strings for uint256;

    uint256 public constant VAULT_DOMAIN = 1;

    address public token;
    address public launcher;
    address public creator;
    address public quoteToken;
    address public claimVerifier;
    uint256 public launchId;
    uint256 public allocationRoot;
    uint256 public totalWeight;

    uint256 public currentEpoch;
    uint256 public accountedBalance;
    uint256 public totalRevenue;

    mapping(uint256 => uint256) public epochYield;
    mapping(uint256 => bool) public claimNullifiers;

    error ZeroRecipient();
    error InvalidConfig();
    error NoNewRevenue();
    error InvalidEpoch();
    error InvalidPublicInputs();
    error NullifierAlreadyUsed();
    error InvalidProof();

    event YieldEpochSnapshotted(uint256 indexed epochId, uint256 amount);
    event StealthYieldClaimed(
        uint256 indexed claimNullifier,
        uint256 indexed epochId,
        address indexed stealthRecipient,
        uint256 amount
    );

    constructor() {
        _disableInitializers();
    }

    function initialize(
        address token_,
        address launcher_,
        address creator_,
        address quoteToken_,
        address claimVerifier_,
        uint256 launchId_,
        uint256 allocationRoot_,
        uint256 totalWeight_
    ) external initializer {
        if (
            token_ == address(0) || launcher_ == address(0) || creator_ == address(0)
                || quoteToken_ == address(0) || claimVerifier_ == address(0)
                || allocationRoot_ == 0 || totalWeight_ == 0
        ) {
            revert InvalidConfig();
        }
        token = token_;
        launcher = launcher_;
        creator = creator_;
        quoteToken = quoteToken_;
        claimVerifier = claimVerifier_;
        launchId = launchId_;
        allocationRoot = allocationRoot_;
        totalWeight = totalWeight_;
    }

    /// @notice Seal newly accrued quoteToken trading-tax revenue into the next claimable epoch.
    function snapshotEpoch() external returns (uint256 epochId, uint256 delta) {
        uint256 bal = IERC20(quoteToken).balanceOf(address(this));
        if (bal <= accountedBalance) revert NoNewRevenue();
        delta = bal - accountedBalance;
        accountedBalance = bal;
        totalRevenue += delta;

        epochId = currentEpoch;
        epochYield[epochId] = delta;
        currentEpoch = epochId + 1;

        emit YieldEpochSnapshotted(epochId, delta);
    }

    /// @notice Preview pro-rata quoteToken yield for a ticket weight in a snapshotted epoch.
    function previewEpochPayout(uint256 epochId, uint256 ticketAmount) public view returns (uint256) {
        if (epochId >= currentEpoch) return 0;
        return (epochYield[epochId] * ticketAmount) / totalWeight;
    }

    /// @notice Privately claim accrued trading-tax revenue for one epoch to a fresh stealth address.
    /// @dev Public signals order from stealth_claim.circom:
    ///      [0] claimNullifier
    ///      [1] allocationRoot
    ///      [2] launchId
    ///      [3] vaultDomain (must be 1)
    ///      [4] epochId (trancheIndex slot)
    ///      [5] ticketAmount
    ///      [6] stealthRecipient (uint160)
    function claimYieldToStealth(
        uint256[2] calldata a,
        uint256[2][2] calldata b,
        uint256[2] calldata c,
        uint256[7] calldata publicSignals,
        address stealthRecipient
    ) external returns (uint256 payout) {
        if (stealthRecipient == address(0)) revert ZeroRecipient();

        uint256 claimNullifier = publicSignals[0];
        if (publicSignals[1] != allocationRoot) revert InvalidPublicInputs();
        if (publicSignals[2] != launchId) revert InvalidPublicInputs();
        if (publicSignals[3] != VAULT_DOMAIN) revert InvalidPublicInputs();

        uint256 epochId = publicSignals[4];
        if (epochId >= currentEpoch) revert InvalidEpoch();
        if (publicSignals[6] != uint256(uint160(stealthRecipient))) revert InvalidProof();
        if (claimNullifiers[claimNullifier]) revert NullifierAlreadyUsed();

        bool ok = IClaimGroth16Verifier(claimVerifier).verifyProof(a, b, c, publicSignals);
        if (!ok) revert InvalidProof();

        claimNullifiers[claimNullifier] = true;
        payout = (epochYield[epochId] * publicSignals[5]) / totalWeight;
        accountedBalance -= payout;
        quoteToken.safeTransfer(stealthRecipient, payout);

        emit StealthYieldClaimed(claimNullifier, epochId, stealthRecipient, payout);
    }

    /// @inheritdoc DirectLaunchVaultBase
    function description() public view override returns (string memory) {
        return string.concat(
            "NullcardTaxYieldVault: 80% of Flap trading-tax revenue in quoteToken ",
            Strings.toHexString(quoteToken),
            " accrues here for anonymous contributors of launcher ",
            Strings.toHexString(launcher),
            ". Recognized revenue: ",
            totalRevenue.toString(),
            " wei across ",
            currentEpoch.toString(),
            " epochs. Claims require a Groth16 proof (vaultDomain=1) and pay out to fresh stealth addresses."
        );
    }

    /// @inheritdoc DirectLaunchVaultBase
    function vaultUISchema() public pure override returns (VaultUISchema memory schema) {
        schema.vaultType = "NullcardTaxYieldVault";
        schema.description =
            "ZK stealth tax-yield vault: anonymous fair-launch contributors claim epoch trading-tax revenue to fresh unlinked stealth addresses using Groth16 proofs.";
        schema.methods = new VaultMethodSchema[](2);

        schema.methods[0].name = "snapshotEpoch";
        schema.methods[0].description = "Seal newly accrued trading-tax quoteToken revenue into a new claimable epoch.";
        schema.methods[0].inputs = new FieldDescriptor[](0);
        schema.methods[0].outputs = new FieldDescriptor[](2);
        schema.methods[0].outputs[0] = FieldDescriptor("epochId", "uint256", "Sealed epoch id", 0);
        schema.methods[0].outputs[1] = FieldDescriptor("delta", "uint256", "Revenue snapshotted", 18);

        schema.methods[1].name = "previewEpochPayout";
        schema.methods[1].description = "Preview pro-rata quoteToken payout for a ticket weight in an epoch.";
        schema.methods[1].inputs = new FieldDescriptor[](2);
        schema.methods[1].inputs[0] = FieldDescriptor("epochId", "uint256", "Epoch id", 0);
        schema.methods[1].inputs[1] = FieldDescriptor("ticketAmount", "uint256", "Uniform ticket weight", 18);
        schema.methods[1].outputs = new FieldDescriptor[](1);
        schema.methods[1].outputs[0] = FieldDescriptor("payout", "uint256", "Claimable quoteToken", 18);
    }
}
