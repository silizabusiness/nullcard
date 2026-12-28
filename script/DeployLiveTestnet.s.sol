// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Script, console2} from "forge-std/Script.sol";
import {EntryGroth16Verifier} from "src/verifiers/EntryGroth16Verifier.sol";
import {ClaimGroth16Verifier} from "src/verifiers/ClaimGroth16Verifier.sol";
import {NullcardLauncherFactory} from "src/NullcardLauncherFactory.sol";
import {NullcardVaultFactory} from "src/NullcardVaultFactory.sol";

/// @title DeployLiveTestnet
/// @notice Deploys Nullcard's real Groth16 verifiers and paired Flap Pool Launch factories
///         (lf-v1 + pl-v1) to live BSC Testnet (chainId 97).
///         Usage:
///           PRIVATE_KEY=0x... forge script script/DeployLiveTestnet.s.sol:DeployLiveTestnet \
///             --rpc-url https://bsc-testnet.publicnode.com --broadcast
contract DeployLiveTestnet is Script {
    address internal constant PORTAL = 0x000042108465206185A077Edc3F3fd2b49060000;
    address internal constant GUARDIAN = 0x00004d58290854c5E9880F4b5B1993c6Ad8b0000;
    address internal constant TEST_USD = 0x190C989D5665a0e404B444b53CAE9AbCfb600157;

    function run() external {
        require(block.chainid == 97, "Must deploy on BSC Testnet (chainId 97)");
        uint256 pk = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(pk);
        console2.log("Deployer:", deployer);
        console2.log("Balance (wei):", deployer.balance);
        require(deployer.balance >= 0.02 ether, "Fund deployer with >= 0.05 tBNB before broadcasting");

        vm.startBroadcast(pk);

        EntryGroth16Verifier entryVerifier = new EntryGroth16Verifier();
        ClaimGroth16Verifier claimVerifier = new ClaimGroth16Verifier();
        NullcardLauncherFactory launcherFactory = new NullcardLauncherFactory(PORTAL, GUARDIAN);
        NullcardVaultFactory vaultFactory = new NullcardVaultFactory(address(launcherFactory), TEST_USD);
        launcherFactory.setPairedVaultFactory(address(vaultFactory));

        vm.stopBroadcast();

        console2.log("EntryGroth16Verifier:", address(entryVerifier));
        console2.log("ClaimGroth16Verifier:", address(claimVerifier));
        console2.log("NullcardLauncherFactory (lf-v1):", address(launcherFactory));
        console2.log("NullcardVaultFactory (pl-v1):", address(vaultFactory));
    }
}
