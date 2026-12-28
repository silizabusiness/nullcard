import fs from "node:fs";
import path from "node:path";
import { ethers } from "ethers";

/**
 * Nullcard — Live BSC Testnet End-to-End Rehearsal Script
 *
 * Requires:
 *   PRIVATE_KEY           (never logged!)
 *   BSC_TESTNET_RPC_URL   (defaults to https://bsc-testnet.publicnode.com)
 *   ENTRY_VERIFIER        (deployed EntryGroth16Verifier)
 *   CLAIM_VERIFIER        (deployed ClaimGroth16Verifier)
 *   LAUNCHER_FACTORY      (deployed NullcardLauncherFactory)
 *   VAULT_FACTORY         (deployed NullcardVaultFactory)
 */

const RPC = process.env.BSC_TESTNET_RPC_URL || "https://bsc-testnet.publicnode.com";
const PORTAL = "0x000042108465206185A077Edc3F3fd2b49060000";
const TOKEN_IMPL = "0x7777c57ff7dc441c1715b2e36fa581c48B782222";
const TEST_USD = "0x190C989D5665a0e404B444b53CAE9AbCfb600157";

const PORTAL_ABI = [
  "function SALT_LOCK_FEE() view returns (uint256)",
  "function newLauncher(address launcherFactory, bytes data) payable returns (address)"
];
const USD_ABI = [
  "function mint(address to, uint256 amount)",
  "function approve(address spender, uint256 amount) returns (bool)",
  "function balanceOf(address owner) view returns (uint256)"
];
const LAUNCHER_ABI = [
  "function enterAnonymously(uint256[2] a, uint256[2][2] b, uint256[2] c, uint256[5] publicSignals)",
  "function executeFlapLaunch(uint256 allocationRoot_) returns (address token_, address pool_)",
  "function vestingVault() view returns (address)",
  "function taxYieldVault() view returns (address)",
  "function token() view returns (address)",
  "function pool() view returns (address)"
];

function predictClone(impl, salt, deployer) {
  const initCode =
    "0x3d602d80600a3d3981f3363d3d373d3d3d363d73" +
    impl.slice(2).toLowerCase() +
    "5af43d82803e903d91602b57fd5bf3";
  const initCodeHash = ethers.keccak256(initCode);
  return ethers.getCreate2Address(deployer, salt, initCodeHash);
}

function mineVanitySalt(seedStr) {
  const seed = ethers.id(seedStr);
  for (let i = 0n; ; i++) {
    const salt = ethers.solidityPackedKeccak256(["bytes32", "uint256"], [seed, i]);
    const predicted = predictClone(TOKEN_IMPL, salt, PORTAL);
    if (predicted.toLowerCase().endsWith("7777")) {
      return { salt, predicted };
    }
  }
}

async function main() {
  const pk = process.env.PRIVATE_KEY;
  if (!pk) throw new Error("Set PRIVATE_KEY env var before running live rehearsal.");

  const entryVerifier = process.env.ENTRY_VERIFIER;
  const claimVerifier = process.env.CLAIM_VERIFIER;
  const launcherFactory = process.env.LAUNCHER_FACTORY;
  const vaultFactory = process.env.VAULT_FACTORY;
  if (!entryVerifier || !claimVerifier || !launcherFactory || !vaultFactory) {
    throw new Error("Set ENTRY_VERIFIER, CLAIM_VERIFIER, LAUNCHER_FACTORY, and VAULT_FACTORY env vars.");
  }

  const provider = new ethers.JsonRpcProvider(RPC);
  const wallet = new ethers.Wallet(pk, provider);
  const bal = await provider.getBalance(wallet.address);
  console.log("Signer:", wallet.address, "tBNB:", ethers.formatEther(bal));
  if (bal < ethers.parseEther("0.02")) {
    throw new Error("Insufficient tBNB balance (< 0.02 tBNB). Fund wallet first.");
  }

  const fixtures = JSON.parse(
    fs.readFileSync(path.join(process.cwd(), "circuits", "fixtures", "nullcard-fixtures.json"), "utf8")
  );

  const portal = new ethers.Contract(PORTAL, PORTAL_ABI, wallet);
  const usd = new ethers.Contract(TEST_USD, USD_ABI, wallet);

  // 1. Mine vanity ...7777 salt
  const { salt, predicted } = mineVanitySalt(`nullcard-live-${Date.now()}`);
  console.log("Mined vanity salt:", salt, "-> predicted token:", predicted);

  // 2. Encode NullcardConfig and call Portal.newLauncher
  const coder = ethers.AbiCoder.defaultAbiCoder();
  const cfgEncoded = coder.encode(
    [
      "tuple(string name,string symbol,string meta,bytes32 salt,uint256 launchId,uint256 credentialRoot,uint256 ticketAmount,uint256 maxTickets,uint256 saleDuration,uint256 cliffDuration,uint256 trancheDuration,uint8 trancheCount,address quoteToken,address vaultFactory,address entryVerifier,address claimVerifier)"
    ],
    [
      {
        name: "Nullcard Protocol",
        symbol: "NULLC",
        meta: "ipfs://bafkreinullcardzkfairlaunchmetadata",
        salt,
        launchId: BigInt(fixtures.launchId),
        credentialRoot: BigInt(fixtures.credentialRoot),
        ticketAmount: BigInt(fixtures.ticketAmount),
        maxTickets: 3n,
        saleDuration: 3n * 86400n,
        cliffDuration: 60n, // 60s cliff for fast live testnet verification
        trancheDuration: 60n,
        trancheCount: 4,
        quoteToken: TEST_USD,
        vaultFactory,
        entryVerifier,
        claimVerifier
      }
    ]
  );

  const lockFee = await portal.SALT_LOCK_FEE();
  const txNew = await portal.newLauncher(launcherFactory, cfgEncoded, { value: lockFee });
  const rcNew = await txNew.wait();
  console.log("newLauncher tx:", rcNew.hash);

  // Extract launcher address from logs or return value via staticCall check
  const launcherTopic = ethers.id("NullcardLauncherCreated(address,address,bytes32,uint256)");
  const createdLog = rcNew.logs.find((l) => l.topics[0] === launcherTopic);
  if (!createdLog) throw new Error("NullcardLauncherCreated log not found");
  const launcherAddr = ethers.getAddress("0x" + createdLog.topics[1].slice(26));
  console.log("NullcardLauncher deployed:", launcherAddr);

  const launcher = new ethers.Contract(launcherAddr, LAUNCHER_ABI, wallet);

  // 3. Mint 1,500 test USD and approve launcher
  const totalUsd = BigInt(fixtures.ticketAmount) * 3n;
  const txMint = await usd.mint(wallet.address, totalUsd);
  await txMint.wait();
  const txApp = await usd.approve(launcherAddr, totalUsd);
  await txApp.wait();
  console.log("Minted & approved 1,500 test USD");

  // 4. Submit 3 real Groth16 anonymous entries
  const entryTxs = [];
  for (let i = 0; i < 3; i++) {
    const p = fixtures.entryProofs[i];
    const tx = await launcher.enterAnonymously(p.a, p.b, p.c, p.publicSignals);
    const rc = await tx.wait();
    entryTxs.push(rc.hash);
    console.log(`Entry #${i} tx:`, rc.hash);
  }

  // 5. Execute real Flap launchTaxTokenV2
  const txLaunch = await launcher.executeFlapLaunch(BigInt(fixtures.allocationRoot));
  const rcLaunch = await txLaunch.wait();
  console.log("executeFlapLaunch tx:", rcLaunch.hash);

  const token = await launcher.token();
  const pool = await launcher.pool();
  const vestingVault = await launcher.vestingVault();
  const taxYieldVault = await launcher.taxYieldVault();

  const summary = {
    network: "bsc-testnet",
    chainId: 97,
    portal: PORTAL,
    quoteToken: TEST_USD,
    entryVerifier,
    claimVerifier,
    launcherFactory,
    vaultFactory,
    launcher: launcherAddr,
    token,
    pool,
    vestingVault,
    taxYieldVault,
    txs: {
      newLauncher: rcNew.hash,
      entries: entryTxs,
      executeFlapLaunch: rcLaunch.hash
    }
  };

  fs.writeFileSync(
    path.join(process.cwd(), "circuits", "fixtures", "live-testnet-receipts.json"),
    JSON.stringify(summary, null, 2) + "\n"
  );
  console.log("Saved live testnet receipts:", JSON.stringify(summary, null, 2));
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
