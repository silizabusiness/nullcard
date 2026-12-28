// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Initializable} from "@openzeppelin-contracts-upgradeable/proxy/utils/Initializable.sol";
import {SafeTransferLib} from "solady/utils/SafeTransferLib.sol";
import {IPortal, IPortalTypes} from "src/flap/IPortal.sol";
import {LauncherBase} from "src/flap/LauncherBase.sol";
import {Distribution, DistributionTarget} from "src/flap/Distribution.sol";
import {LaunchExtensionHelper} from "src/flap/LaunchExtensionHelper.sol";
import {LauncherDescription} from "src/flap/LauncherHelper.sol";
import {IEntryGroth16Verifier} from "src/interfaces/IGroth16Verifiers.sol";
import {NullcardVestingVault} from "src/NullcardVestingVault.sol";

string constant NULLCARD_TITLE_ZH = unicode"Nullcard 零知识匿名凭证发射";
string constant NULLCARD_TITLE_EN = "Nullcard ZK Anonymous-Credential Fair Launch";
string constant NULLCARD_SUMMARY_ZH =
    unicode"通过 Circom Poseidon Groth16 证明实现匿名凭证单票公平发射：1 凭证 = 1 入场机会，零链上身份关联。达到目标后直接调用 Flap Portal launchTaxTokenV2 发射代币，50% 供应注入池子并销毁 LP，50% 进入隐私锁仓金库，80% 交易税流入隐私收益金库，全程支持隐身地址领取。";
string constant NULLCARD_SUMMARY_EN =
    "ZK anonymous-credential fair launch powered by Circom Poseidon Groth16 proofs: 1 credential = 1 uniform ticket per launch with zero on-chain identity link. Calls Flap Portal launchTaxTokenV2 directly: 50% supply seeds the V2 pool with burned LP, 50% vests through NullcardVestingVault, and 80% of trading tax routes to NullcardTaxYieldVault for private stealth claims.";

struct NullcardConfig {
    string name;
    string symbol;
    string meta;
    bytes32 salt;
    uint256 launchId;
    uint256 credentialRoot;
    uint256 ticketAmount;
    uint256 maxTickets;
    uint256 saleDuration;
    uint256 cliffDuration;
    uint256 trancheDuration;
    uint8 trancheCount;
    address quoteToken;
    address vaultFactory;
    address entryVerifier;
    address claimVerifier;
}

/// @title NullcardLauncher
/// @notice Flap Pool Launch lf-v1 Launcher enforcing ZK anonymous-credential 1-ticket entry
///         via real Groth16 verification, then launching directly on Flap Portal
///         (0x000042108465206185A077Edc3F3fd2b49060000) with paired NullcardVestingVault
///         and NullcardTaxYieldVault (pl-v1).
contract NullcardLauncher is LauncherBase, Initializable {
    using SafeTransferLib for address;

    uint256 public constant TOTAL_SUPPLY = 1_000_000 ether;
    uint256 public constant POOL_TOKEN = 500_000 ether;
    uint256 public constant DISTRIBUTED_TOKEN = 500_000 ether;

    address public hub;
    address public creator;
    address public quoteToken;
    address public vaultFactory;
    address public entryVerifier;
    address public claimVerifier;

    string public name;
    string public symbol;
    string public meta;
    bytes32 public launchSalt;

    uint256 public launchId;
    uint256 public credentialRoot;
    uint256 public ticketAmount;
    uint256 public maxTickets;
    uint256 public targetRaise;
    uint256 public saleDeadline;
    uint256 public cliffDuration;
    uint256 public trancheDuration;
    uint8 public trancheCount;

    uint256 public raised;
    bool public launching;
    bool public launched;

    uint256 public allocationRoot;
    address public token;
    address public pool;
    address public vestingVault;
    address public taxYieldVault;

    mapping(uint256 => bool) public entryNullifiers;
    uint256[] public allocationCommitments;

    error InvalidConfig();
    error NotCreator();
    error LaunchInProgress();
    error AlreadyLaunched();
    error SaleClosed();
    error CapReached();
    error TargetNotMet();
    error InvalidPublicInputs();
    error NullifierAlreadyUsed();
    error InvalidProof();
    error InvalidAllocationRoot();

    event AnonymousEntryAccepted(
        uint256 indexed entryNullifier,
        uint256 indexed allocationCommitment,
        uint256 indexed index,
        uint256 ticketAmount
    );
    event NullcardLaunched(
        address indexed token,
        address indexed pool,
        address vestingVault,
        address taxYieldVault,
        uint256 allocationRoot
    );

    constructor() {
        _disableInitializers();
    }

    function initialize(address hub_, address creator_, NullcardConfig calldata c) external payable initializer {
        if (
            hub_ == address(0) || creator_ == address(0) || c.quoteToken == address(0)
                || c.vaultFactory == address(0) || c.entryVerifier == address(0) || c.claimVerifier == address(0)
                || c.salt == bytes32(0) || c.launchId == 0 || c.credentialRoot == 0
                || c.ticketAmount == 0 || c.maxTickets == 0 || c.saleDuration == 0 || c.trancheCount == 0
        ) {
            revert InvalidConfig();
        }

        hub = hub_;
        creator = creator_;
        quoteToken = c.quoteToken;
        vaultFactory = c.vaultFactory;
        entryVerifier = c.entryVerifier;
        claimVerifier = c.claimVerifier;

        name = c.name;
        symbol = c.symbol;
        meta = c.meta;
        launchSalt = c.salt;

        launchId = c.launchId;
        credentialRoot = c.credentialRoot;
        ticketAmount = c.ticketAmount;
        maxTickets = c.maxTickets;
        targetRaise = c.ticketAmount * c.maxTickets;
        saleDeadline = block.timestamp + c.saleDuration;
        cliffDuration = c.cliffDuration;
        trancheDuration = c.trancheDuration;
        trancheCount = c.trancheCount;

        // Lock vanity salt directly from Launcher so Flap Portal records this Launcher as the locker
        uint256 fee = IPortal(hub_).SALT_LOCK_FEE();
        if (msg.value != fee) revert InvalidConfig();
        IPortal(hub_).lockSalt{value: fee}(c.salt, uint8(IPortalTypes.LaunchKind.DIRECT_V2_POOL_TAX));
    }

    function _getHub() internal view override returns (address) {
        return hub;
    }

    /// @inheritdoc LauncherBase
    function _description() internal view override returns (LauncherDescription memory d) {
        d.name = name;
        d.symbol = symbol;
        d.quoteToken = quoteToken;
        d.targetRaise = targetRaise;
        d.poolTokenRatio = (POOL_TOKEN * 1e18) / TOTAL_SUPPLY;
        d.titleZh = NULLCARD_TITLE_ZH;
        d.titleEn = NULLCARD_TITLE_EN;
        d.summaryZh = NULLCARD_SUMMARY_ZH;
        d.summaryEn = NULLCARD_SUMMARY_EN;
    }

    function commitmentCount() external view returns (uint256) {
        return allocationCommitments.length;
    }

    /// @notice Enter the fair launch anonymously with a real Groth16 credential proof.
    /// @dev Public signals order from credential_entry.circom:
    ///      [0] entryNullifier
    ///      [1] allocationCommitment
    ///      [2] credentialRoot
    ///      [3] launchId
    ///      [4] ticketAmount
    function enterAnonymously(
        uint256[2] calldata a,
        uint256[2][2] calldata b,
        uint256[2] calldata c,
        uint256[5] calldata publicSignals
    ) external {
        if (launching) revert LaunchInProgress();
        if (launched) revert AlreadyLaunched();
        if (block.timestamp >= saleDeadline) revert SaleClosed();
        if (allocationCommitments.length >= maxTickets) revert CapReached();

        uint256 entryNullifier = publicSignals[0];
        uint256 allocationCommitment = publicSignals[1];
        if (publicSignals[2] != credentialRoot) revert InvalidPublicInputs();
        if (publicSignals[3] != launchId) revert InvalidPublicInputs();
        if (publicSignals[4] != ticketAmount) revert InvalidPublicInputs();

        if (entryNullifiers[entryNullifier]) revert NullifierAlreadyUsed();

        bool ok = IEntryGroth16Verifier(entryVerifier).verifyProof(a, b, c, publicSignals);
        if (!ok) revert InvalidProof();

        entryNullifiers[entryNullifier] = true;
        quoteToken.safeTransferFrom(msg.sender, address(this), ticketAmount);

        uint256 idx = allocationCommitments.length;
        allocationCommitments.push(allocationCommitment);
        raised += ticketAmount;

        emit AnonymousEntryAccepted(entryNullifier, allocationCommitment, idx, ticketAmount);
    }

    /// @notice Execute real Flap Portal launchTaxTokenV2 once targetRaise is met.
    ///         Deploys NullcardVestingVault, routes 50% supply there via DistributionTarget.EXPLICIT,
    ///         seeds the V2 pool with targetRaise quoteToken (LP burned by Portal), and wires
    ///         NullcardTaxYieldVault (pl-v1) into the 80% VAULT tax slot.
    function executeFlapLaunch(uint256 allocationRoot_) external returns (address token_, address pool_) {
        if (msg.sender != creator) revert NotCreator();
        if (launching) revert LaunchInProgress();
        if (launched) revert AlreadyLaunched();
        if (raised != targetRaise) revert TargetNotMet();
        if (allocationRoot_ == 0) revert InvalidAllocationRoot();

        allocationRoot = allocationRoot_;

        NullcardVestingVault vv = new NullcardVestingVault(
            hub,
            address(this),
            claimVerifier,
            launchId,
            allocationRoot_,
            targetRaise,
            block.timestamp + cliffDuration,
            trancheDuration,
            trancheCount
        );
        vestingVault = address(vv);

        IPortalTypes.CreateTaxTokenParams memory p = _buildParams();
        Distribution memory dist = Distribution({
            target: DistributionTarget.EXPLICIT,
            strategy: address(vv),
            amount: uint128(DISTRIBUTED_TOKEN),
            configData: ""
        });
        IPortalTypes.CreatorBuyParams memory creatorBuy;

        quoteToken.safeApprove(hub, targetRaise);

        launching = true;
        (token_, pool_) = IPortal(hub).launchTaxTokenV2(p, dist, creatorBuy);
        launching = false;

        launched = true;
        token = token_;
        pool = pool_;
        (address tv,) = IPortal(hub).getLaunchVault(token_);
        taxYieldVault = tv;

        emit NullcardLaunched(token_, pool_, address(vv), taxYieldVault, allocationRoot_);
    }

    function _buildParams() private view returns (IPortalTypes.CreateTaxTokenParams memory p) {
        p.name = name;
        p.symbol = symbol;
        p.meta = meta;
        p.totalSupply = TOTAL_SUPPLY;
        p.salt = launchSalt;
        p.quoteToken = quoteToken;
        p.dexId = 0;
        p.poolQuote = targetRaise;
        p.poolToken = POOL_TOKEN;
        p.buyTaxRate = 300;
        p.sellTaxRate = 500;
        p.taxDuration = 30 days;
        p.antiFarmerDuration = 1 days;
        p.feeConfigs = _feeConfigs();
        p.exemptAddrs = new address[](0);
        (p.extensionID, p.extensionData) = LaunchExtensionHelper.encodeCreator(creator);
    }

    function _feeConfigs() private view returns (IPortalTypes.FeeConfig[] memory fees) {
        fees = new IPortalTypes.FeeConfig[](2);
        fees[0] = IPortalTypes.FeeConfig({
            feeType: IPortalTypes.FeeSlotType.VAULT,
            bps: 8000,
            configData: abi.encode(
                IPortalTypes.FeeConfigVault({vaultFactory: vaultFactory, vaultData: abi.encode(address(this))})
            )
        });
        fees[1] = IPortalTypes.FeeConfig({feeType: IPortalTypes.FeeSlotType.DEFLATION, bps: 2000, configData: ""});
    }
}
