// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Test, console2} from "forge-std/Test.sol";
import {IERC20} from "@openzeppelin/token/ERC20/IERC20.sol";
import {ClonesUpgradeable} from "@openzeppelin-contracts-upgradeable/proxy/ClonesUpgradeable.sol";

import {IPortal, IPortalTypes} from "src/flap/IPortal.sol";
import {Distribution} from "src/flap/Distribution.sol";
import {LaunchVaultAddresses} from "src/flap/LaunchVaultAddresses.sol";
import {EntryGroth16Verifier} from "src/verifiers/EntryGroth16Verifier.sol";
import {ClaimGroth16Verifier} from "src/verifiers/ClaimGroth16Verifier.sol";
import {NullcardLauncher, NullcardConfig} from "src/NullcardLauncher.sol";
import {NullcardLauncherFactory} from "src/NullcardLauncherFactory.sol";
import {NullcardVaultFactory} from "src/NullcardVaultFactory.sol";
import {NullcardVestingVault} from "src/NullcardVestingVault.sol";
import {NullcardTaxYieldVault} from "src/NullcardTaxYieldVault.sol";
import {ProofFixtures} from "test/ProofFixtures.sol";

interface ITestUSD is IERC20 {
    function mint(address to, uint256 amount) external;
}

interface IVersioned {
    function version() external view returns (string memory);
}

interface ITaxTokenLike {
    function taxProcessor() external view returns (address);
}

interface ITaxProcessorLike {
    function dispatch() external;
}

interface IV2Router {
    function swapExactTokensForTokensSupportingFeeOnTransferTokens(
        uint256 amountIn,
        uint256 amountOutMin,
        address[] calldata path,
        address to,
        uint256 deadline
    ) external;
}

/// @title NullcardBSCTestForkTest
/// @notice End-to-end live-fork test suite against the REAL Flap Pool Launch Portal
///         (0x000042108465206185A077Edc3F3fd2b49060000) and BSC Testnet USD
///         (0x190C989D5665a0e404B444b53CAE9AbCfb600157) using REAL snarkjs Groth16 proofs.
contract NullcardBSCTestForkTest is Test {
    address internal constant PORTAL = 0x000042108465206185A077Edc3F3fd2b49060000;
    address internal constant GUARDIAN = 0x00004d58290854c5E9880F4b5B1993c6Ad8b0000;
    address internal constant TOKEN_IMPL = 0x7777c57ff7dc441c1715b2e36fa581c48B782222;
    address internal constant TEST_USD = 0x190C989D5665a0e404B444b53CAE9AbCfb600157;
    address internal constant V2_ROUTER = 0xc9D63ddCB9549578057EAB6A83a543DdFEE2b8c3;

    address internal creator = address(uint160(0xC0DE0101));
    address internal alice   = address(uint160(0xC0DE0102));
    address internal bob     = address(uint160(0xC0DE0103));
    address internal carol   = address(uint160(0xC0DE0104));
    address internal trader  = address(uint160(0xC0DE0105));
    address internal attacker = address(uint160(0xBAD00001));

    IPortal internal portal = IPortal(PORTAL);
    ITestUSD internal usd = ITestUSD(TEST_USD);

    EntryGroth16Verifier internal entryVerifier;
    ClaimGroth16Verifier internal claimVerifier;
    NullcardLauncherFactory internal launcherFactory;
    NullcardVaultFactory internal vaultFactory;

    uint256 internal saltNonce;

    function setUp() public {
        string memory rpc = vm.envOr("BSC_TESTNET_RPC_URL", string("https://bsc-testnet.publicnode.com"));
        vm.createSelectFork(rpc);
        assertEq(block.chainid, 97, "must fork BSC Testnet (chainId 97)");
        assertEq(LaunchVaultAddresses.hub(), PORTAL, "hub mismatch");
        assertEq(LaunchVaultAddresses.guardian(), GUARDIAN, "guardian mismatch");

        vm.deal(creator, 5 ether);
        vm.deal(alice, 1 ether);
        vm.deal(bob, 1 ether);
        vm.deal(carol, 1 ether);
        vm.deal(trader, 5 ether);

        // Deploy real Groth16 verifiers & paired lf-v1 / pl-v1 factories
        vm.startPrank(creator);
        entryVerifier = new EntryGroth16Verifier();
        claimVerifier = new ClaimGroth16Verifier();
        launcherFactory = new NullcardLauncherFactory(PORTAL, GUARDIAN);
        vaultFactory = new NullcardVaultFactory(address(launcherFactory), TEST_USD);
        launcherFactory.setPairedVaultFactory(address(vaultFactory));
        vm.stopPrank();
    }

    function _mineSalt(bytes32 seed) internal returns (bytes32 salt) {
        uint256 start = ++saltNonce << 128;
        for (uint256 i = start;; ++i) {
            assembly ("memory-safe") {
                mstore(0x00, seed)
                mstore(0x20, i)
                salt := keccak256(0x00, 0x40)
            }
            if (uint16(uint160(ClonesUpgradeable.predictDeterministicAddress(TOKEN_IMPL, salt, PORTAL))) == 0x7777) {
                return salt;
            }
        }
    }

    function _createLauncher(bytes32 saltSeed) internal returns (NullcardLauncher launcher) {
        bytes32 salt = _mineSalt(saltSeed);
        NullcardConfig memory cfg = NullcardConfig({
            name: "Nullcard Protocol",
            symbol: "NULLC",
            meta: "ipfs://bafkreinullcardzkfairlaunchmetadata",
            salt: salt,
            launchId: ProofFixtures.LAUNCH_ID,
            credentialRoot: ProofFixtures.CREDENTIAL_ROOT,
            ticketAmount: ProofFixtures.TICKET_AMOUNT,
            maxTickets: 3,
            saleDuration: 3 days,
            cliffDuration: 7 days,
            trancheDuration: 7 days,
            trancheCount: 4,
            quoteToken: TEST_USD,
            vaultFactory: address(vaultFactory),
            entryVerifier: address(entryVerifier),
            claimVerifier: address(claimVerifier)
        });

        uint256 lockFee = portal.SALT_LOCK_FEE();
        vm.prank(creator);
        address addr = portal.newLauncher{value: lockFee}(address(launcherFactory), abi.encode(cfg));
        launcher = NullcardLauncher(addr);
    }

    function _submitEntry(
        NullcardLauncher launcher,
        address participant,
        uint256[2] memory a,
        uint256[2][2] memory b,
        uint256[2] memory c,
        uint256[5] memory pub
    ) internal {
        usd.mint(participant, ProofFixtures.TICKET_AMOUNT);
        vm.startPrank(participant);
        usd.approve(address(launcher), ProofFixtures.TICKET_AMOUNT);
        launcher.enterAnonymously(a, b, c, pub);
        vm.stopPrank();
    }

    function test_01_portalStateAndFactorySpecs() public view {
        string memory ver = IVersioned(PORTAL).version();
        console2.log("Live BSC Testnet Flap Portal version:", ver);
        assertEq(portal.SALT_LOCK_FEE(), 0.005 ether, "expected 0.005 tBNB salt lock fee");
        assertEq(launcherFactory.factorySpecVersion(), "lf-v1");
        assertEq(vaultFactory.factorySpecVersion(), "pl-v1");
        assertTrue(vaultFactory.isQuoteTokenSupported(TEST_USD));
        assertFalse(vaultFactory.isQuoteTokenSupported(address(0)));
    }

    function test_02_anonymousEntries_replayAndTamperReverts() public {
        NullcardLauncher launcher = _createLauncher("nullcard-entry-checks");
        assertTrue(bytes(launcher.description()).length > 100, "launcher description JSON v1");

        // Entry 0 succeeds
        (uint256[2] memory a0, uint256[2][2] memory b0, uint256[2] memory c0, uint256[5] memory pub0) =
            ProofFixtures.entryProof0();
        _submitEntry(launcher, alice, a0, b0, c0, pub0);
        assertEq(launcher.commitmentCount(), 1);
        assertTrue(launcher.entryNullifiers(pub0[0]));

        // Replay of credential 0 reverts NullifierAlreadyUsed
        usd.mint(attacker, ProofFixtures.TICKET_AMOUNT);
        vm.startPrank(attacker);
        usd.approve(address(launcher), ProofFixtures.TICKET_AMOUNT);
        vm.expectRevert(NullcardLauncher.NullifierAlreadyUsed.selector);
        launcher.enterAnonymously(a0, b0, c0, pub0);
        vm.stopPrank();

        // Tampered proof for credential 1 reverts InvalidProof
        (uint256[2] memory a1, uint256[2][2] memory b1, uint256[2] memory c1, uint256[5] memory pub1) =
            ProofFixtures.entryProof1();
        a1[0] ^= 1;
        usd.mint(bob, ProofFixtures.TICKET_AMOUNT);
        vm.startPrank(bob);
        usd.approve(address(launcher), ProofFixtures.TICKET_AMOUNT);
        vm.expectRevert(NullcardLauncher.InvalidProof.selector);
        launcher.enterAnonymously(a1, b1, c1, pub1);
        vm.stopPrank();

        // Valid credential 1 & 2 succeed
        (a1, b1, c1, pub1) = ProofFixtures.entryProof1();
        _submitEntry(launcher, bob, a1, b1, c1, pub1);

        (uint256[2] memory a2, uint256[2][2] memory b2, uint256[2] memory c2, uint256[5] memory pub2) =
            ProofFixtures.entryProof2();
        _submitEntry(launcher, carol, a2, b2, c2, pub2);

        assertEq(launcher.raised(), 1_500 ether, "3 x 500 USD raised");
        assertEq(launcher.commitmentCount(), 3);
    }

    function _enterAllThree(NullcardLauncher launcher) internal {
        {
            (uint256[2] memory a, uint256[2][2] memory b, uint256[2] memory c, uint256[5] memory pub) =
                ProofFixtures.entryProof0();
            _submitEntry(launcher, alice, a, b, c, pub);
        }
        {
            (uint256[2] memory a, uint256[2][2] memory b, uint256[2] memory c, uint256[5] memory pub) =
                ProofFixtures.entryProof1();
            _submitEntry(launcher, bob, a, b, c, pub);
        }
        {
            (uint256[2] memory a, uint256[2][2] memory b, uint256[2] memory c, uint256[5] memory pub) =
                ProofFixtures.entryProof2();
            _submitEntry(launcher, carol, a, b, c, pub);
        }
    }

    function _tradeAndDispatch(address tokenAddr) internal {
        usd.mint(trader, 5_000 ether);
        vm.startPrank(trader);
        usd.approve(V2_ROUTER, 5_000 ether);
        address[] memory buyPath = new address[](2);
        buyPath[0] = TEST_USD;
        buyPath[1] = tokenAddr;
        IV2Router(V2_ROUTER).swapExactTokensForTokensSupportingFeeOnTransferTokens(
            1_000 ether, 0, buyPath, trader, block.timestamp + 600
        );

        uint256 bought = IERC20(tokenAddr).balanceOf(trader);
        assertTrue(bought > 0, "trader bought tokens");
        IERC20(tokenAddr).approve(V2_ROUTER, bought);
        address[] memory sellPath = new address[](2);
        sellPath[0] = tokenAddr;
        sellPath[1] = TEST_USD;
        IV2Router(V2_ROUTER).swapExactTokensForTokensSupportingFeeOnTransferTokens(
            bought / 2, 0, sellPath, trader, block.timestamp + 600
        );
        vm.stopPrank();

        address taxProc = ITaxTokenLike(tokenAddr).taxProcessor();
        ITaxProcessorLike(taxProc).dispatch();
    }

    function test_03_fullEndToEnd_flapLaunch_vestingStealth_and_taxYieldStealth() public {
        NullcardLauncher launcher = _createLauncher("nullcard-e2e-launch");

        // 1. Three real anonymous Groth16 entries (3 x 500 USD = 1,500 USD)
        _enterAllThree(launcher);

        // 2. Execute REAL launchTaxTokenV2 on Flap BSC Testnet Portal!
        vm.prank(creator);
        (address tokenAddr, address poolAddr) = launcher.executeFlapLaunch(ProofFixtures.ALLOCATION_ROOT);

        assertEq(uint16(uint160(tokenAddr)), 0x7777, "Flap token must end in 0x7777");
        assertTrue(poolAddr != address(0), "V2 pool must be created");
        assertTrue(launcher.launched(), "launcher must be marked launched");

        NullcardVestingVault vestingVault = NullcardVestingVault(launcher.vestingVault());
        NullcardTaxYieldVault yieldVault = NullcardTaxYieldVault(launcher.taxYieldVault());
        assertTrue(address(vestingVault) != address(0), "vesting vault deployed");
        assertTrue(address(yieldVault) != address(0), "tax yield vault deployed by Portal");
        assertEq(IERC20(tokenAddr).balanceOf(address(vestingVault)), 500_000 ether, "50% supply routed to vesting vault");

        console2.log("Flap Token (...7777):", tokenAddr);
        console2.log("Flap V2 Pool:", poolAddr);
        console2.log("NullcardVestingVault:", address(vestingVault));
        console2.log("NullcardTaxYieldVault:", address(yieldVault));

        // 3. Vesting cliff enforcement + Stealth Claim + Front-Run & Replay Protection
        uint256 expectedPerTranche = (uint256(500_000 ether) / 4) / 3;
        {
            (uint256[2] memory va0, uint256[2][2] memory vb0, uint256[2] memory vc0, uint256[7] memory vpub0) =
                ProofFixtures.vestingClaim0();

            // Early claim before 7-day cliff reverts CliffNotReached
            vm.expectRevert(NullcardVestingVault.CliffNotReached.selector);
            vestingVault.claimTrancheToStealth(va0, vb0, vc0, vpub0, ProofFixtures.STEALTH_VESTING_0);

            // Warp past 7-day cliff
            vm.warp(block.timestamp + 7 days + 1);

            // Front-run attempt redirecting payout to attacker reverts InvalidProof
            vm.prank(attacker);
            vm.expectRevert(NullcardVestingVault.InvalidProof.selector);
            vestingVault.claimTrancheToStealth(va0, vb0, vc0, vpub0, attacker);

            // Valid stealth claim #0 succeeds
            uint256 paid0 = vestingVault.claimTrancheToStealth(va0, vb0, vc0, vpub0, ProofFixtures.STEALTH_VESTING_0);
            assertEq(paid0, expectedPerTranche, "exact 1/3 of tranche 0");
            assertEq(IERC20(tokenAddr).balanceOf(ProofFixtures.STEALTH_VESTING_0), expectedPerTranche);

            // Double claim reverts NullifierAlreadyUsed
            vm.expectRevert(NullcardVestingVault.NullifierAlreadyUsed.selector);
            vestingVault.claimTrancheToStealth(va0, vb0, vc0, vpub0, ProofFixtures.STEALTH_VESTING_0);
        }
        {
            (uint256[2] memory va1, uint256[2][2] memory vb1, uint256[2] memory vc1, uint256[7] memory vpub1) =
                ProofFixtures.vestingClaim1();
            uint256 paid1 = vestingVault.claimTrancheToStealth(va1, vb1, vc1, vpub1, ProofFixtures.STEALTH_VESTING_1);
            assertEq(paid1, expectedPerTranche);
            assertEq(IERC20(tokenAddr).balanceOf(ProofFixtures.STEALTH_VESTING_1), expectedPerTranche);
        }

        // 4. Real V2 Trading -> Flap TaxProcessor Dispatch -> Private Tax-Yield Stealth Claim
        _tradeAndDispatch(tokenAddr);

        uint256 vaultUsd = usd.balanceOf(address(yieldVault));
        console2.log("Real trading-tax USD accrued in NullcardTaxYieldVault:", vaultUsd);
        assertTrue(vaultUsd > 0, "tax yield vault must receive real Flap trading tax in USD");

        (uint256 epochId, uint256 delta) = yieldVault.snapshotEpoch();
        assertEq(epochId, 0);
        assertEq(delta, vaultUsd);

        {
            (uint256[2] memory ya0, uint256[2][2] memory yb0, uint256[2] memory yc0, uint256[7] memory ypub0) =
                ProofFixtures.yieldClaim0();
            uint256 yieldPaid = yieldVault.claimYieldToStealth(ya0, yb0, yc0, ypub0, ProofFixtures.STEALTH_YIELD_0);
            assertEq(yieldPaid, vaultUsd / 3, "exact 1/3 share of real trading tax USD");
            assertEq(usd.balanceOf(ProofFixtures.STEALTH_YIELD_0), yieldPaid);

            vm.expectRevert(NullcardTaxYieldVault.NullifierAlreadyUsed.selector);
            yieldVault.claimYieldToStealth(ya0, yb0, yc0, ypub0, ProofFixtures.STEALTH_YIELD_0);
        }
    }

    function test_04_vaultFactoryRefusesStrangerLauncher() public {
        IPortalTypes.FeeConfig[] memory fees = new IPortalTypes.FeeConfig[](2);
        fees[0] = IPortalTypes.FeeConfig({
            feeType: IPortalTypes.FeeSlotType.VAULT,
            bps: 8000,
            configData: abi.encode(
                IPortalTypes.FeeConfigVault({vaultFactory: address(vaultFactory), vaultData: abi.encode(attacker)})
            )
        });
        fees[1] = IPortalTypes.FeeConfig({feeType: IPortalTypes.FeeSlotType.DEFLATION, bps: 2000, configData: ""});

        IPortalTypes.CreateTaxTokenParams memory p;
        p.name = "Stranger";
        p.symbol = "STR";
        p.meta = "ipfs://stranger";
        p.totalSupply = 1_000_000 ether;
        p.salt = _mineSalt("nullcard-stranger");
        p.quoteToken = TEST_USD;
        p.poolQuote = 1_500 ether;
        p.poolToken = 1_000_000 ether;
        p.buyTaxRate = 300;
        p.sellTaxRate = 500;
        p.taxDuration = 30 days;
        p.antiFarmerDuration = 1 days;
        p.feeConfigs = fees;
        Distribution memory d;
        IPortalTypes.CreatorBuyParams memory noBuy;

        usd.mint(attacker, 1_500 ether);
        vm.startPrank(attacker);
        usd.approve(PORTAL, 1_500 ether);
        vm.expectRevert(abi.encodeWithSelector(NullcardVaultFactory.NotFromLauncherFactory.selector, attacker));
        portal.launchTaxTokenV2(p, d, noBuy);
        vm.stopPrank();
    }
}
