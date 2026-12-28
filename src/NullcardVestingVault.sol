// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {SafeTransferLib} from "solady/utils/SafeTransferLib.sol";
import {IStrategy} from "src/flap/IStrategy.sol";
import {IClaimGroth16Verifier} from "src/interfaces/IGroth16Verifiers.sol";

/// @title NullcardVestingVault
/// @notice Private nullifier-based cliff & tranche vesting vault receiving the reserved 50%
///         token supply directly from Flap Pool Launch Portal via IStrategy.initializeDistribution.
///
///         Contributors prove membership of their allocationCommitment leaf in allocationRoot
///         using a real Groth16 proof (stealth_claim.circom, vaultDomain = 0), bind a fresh
///         stealthRecipient address inside the proof to block front-running, and spend a
///         per-tranche claimNullifier to prevent double claims.
contract NullcardVestingVault is IStrategy {
    using SafeTransferLib for address;

    uint256 public constant VAULT_DOMAIN = 0;

    address public immutable hub;
    address public immutable launcher;
    address public immutable claimVerifier;
    uint256 public immutable launchId;
    uint256 public immutable allocationRoot;
    uint256 public immutable totalWeight;
    uint256 public immutable cliffTimestamp;
    uint256 public immutable trancheDuration;
    uint8 public immutable trancheCount;

    address public token;
    uint256 public totalAllocation;
    bool public distributionInitialized;

    mapping(uint256 => bool) public claimNullifiers;

    error NotHub();
    error AlreadyInitialized();
    error InvalidConfig();
    error ZeroRecipient();
    error InvalidPublicInputs();
    error InvalidTrancheIndex();
    error CliffNotReached();
    error NullifierAlreadyUsed();
    error InvalidProof();

    event StealthTrancheClaimed(
        uint256 indexed claimNullifier,
        uint8 indexed trancheIndex,
        address indexed stealthRecipient,
        uint256 amount
    );

    constructor(
        address hub_,
        address launcher_,
        address claimVerifier_,
        uint256 launchId_,
        uint256 allocationRoot_,
        uint256 totalWeight_,
        uint256 cliffTimestamp_,
        uint256 trancheDuration_,
        uint8 trancheCount_
    ) {
        if (
            hub_ == address(0) || launcher_ == address(0) || claimVerifier_ == address(0)
                || allocationRoot_ == 0 || totalWeight_ == 0 || trancheCount_ == 0
        ) {
            revert InvalidConfig();
        }
        hub = hub_;
        launcher = launcher_;
        claimVerifier = claimVerifier_;
        launchId = launchId_;
        allocationRoot = allocationRoot_;
        totalWeight = totalWeight_;
        cliffTimestamp = cliffTimestamp_;
        trancheDuration = trancheDuration_;
        trancheCount = trancheCount_;
    }

    /// @inheritdoc IStrategy
    function initializeDistribution(address token_, uint256 amount, bytes calldata, bytes32) external override {
        if (msg.sender != hub) revert NotHub();
        if (distributionInitialized) revert AlreadyInitialized();
        if (token_ == address(0) || amount == 0) revert InvalidConfig();

        distributionInitialized = true;
        token = token_;
        totalAllocation = amount;
        token_.safeTransferFrom(msg.sender, address(this), amount);
        emit FlapDistributionInitialized(token_, amount);
    }

    /// @notice Timestamp when a given tranche index (0-based) unlocks.
    function trancheUnlockTime(uint8 trancheIndex) public view returns (uint256) {
        return cliffTimestamp + uint256(trancheIndex) * trancheDuration;
    }

    /// @notice Preview payout for a given ticket weight in a single tranche.
    function previewTranchePayout(uint256 ticketAmount) public view returns (uint256) {
        uint256 tranchePool = totalAllocation / uint256(trancheCount);
        return (tranchePool * ticketAmount) / totalWeight;
    }

    /// @notice Privately claim one vested tranche directly to a fresh unlinked stealthRecipient.
    /// @dev Public signals order from stealth_claim.circom:
    ///      [0] claimNullifier
    ///      [1] allocationRoot
    ///      [2] launchId
    ///      [3] vaultDomain (must be 0)
    ///      [4] trancheIndex
    ///      [5] ticketAmount
    ///      [6] stealthRecipient (uint160)
    function claimTrancheToStealth(
        uint256[2] calldata a,
        uint256[2][2] calldata b,
        uint256[2] calldata c,
        uint256[7] calldata publicSignals,
        address stealthRecipient
    ) external returns (uint256 payout) {
        if (stealthRecipient == address(0)) revert ZeroRecipient();
        if (!distributionInitialized) revert InvalidConfig();

        uint256 claimNullifier = publicSignals[0];
        if (publicSignals[1] != allocationRoot) revert InvalidPublicInputs();
        if (publicSignals[2] != launchId) revert InvalidPublicInputs();
        if (publicSignals[3] != VAULT_DOMAIN) revert InvalidPublicInputs();

        uint256 trancheIdxRaw = publicSignals[4];
        if (trancheIdxRaw >= uint256(trancheCount)) revert InvalidTrancheIndex();
        uint8 trancheIndex = uint8(trancheIdxRaw);

        // Enforce stealthRecipient binding: any front-runner altering stealthRecipient fails proof validation
        if (publicSignals[6] != uint256(uint160(stealthRecipient))) revert InvalidProof();

        if (block.timestamp < trancheUnlockTime(trancheIndex)) revert CliffNotReached();
        if (claimNullifiers[claimNullifier]) revert NullifierAlreadyUsed();

        bool ok = IClaimGroth16Verifier(claimVerifier).verifyProof(a, b, c, publicSignals);
        if (!ok) revert InvalidProof();

        claimNullifiers[claimNullifier] = true;
        payout = previewTranchePayout(publicSignals[5]);
        token.safeTransfer(stealthRecipient, payout);

        emit StealthTrancheClaimed(claimNullifier, trancheIndex, stealthRecipient, payout);
    }
}
