# Nullcard — ZK Anonymous-Credential Fair Launch + Private Nullifier Vesting & Tax-Yield Stealth Vaults

Built for **BNB Privacy Hackathon (HackQuest) — Track Flap (Privacy-Powered Token Launches)**.

**Nullcard** is the first **ZK anonymous-credential fair launch** paired with **private nullifier vesting** and a **trading-tax stealth yield vault** natively integrated with **Flap Pool Launch Portal v1.3.0** (`0x000042108465206185A077Edc3F3fd2b49060000`) on BNB Smart Chain Testnet.

## Links

- **Live workbench (GitHub Pages):** https://silizabusiness.github.io/nullcard/
- **Pitch deck (PDF):** https://silizabusiness.github.io/nullcard/profile/nullcard-pitch-deck.pdf
- **Source code:** https://github.com/silizabusiness/nullcard
- **Demo video:** [`profile-assets/nullcard-demo-v1.mp4`](profile-assets/nullcard-demo-v1.mp4) (1080p, live interaction, English narration)

## Why Nullcard Is Different

Every other Track Flap submission focuses on commit-reveal sealed auctions or fork-only mocks. Nullcard solves **full-lifecycle participant privacy** across three distinct stages of a Flap Pool Launch using real **Circom 2.x + Poseidon Groth16** proofs verified on-chain:

1. **Anonymous Credential Entry (`credential_entry.circom`, `NullcardLauncher` — `lf-v1`):**
   - Proves membership in a depth-16 Poseidon Merkle tree of approved community credentials without revealing which member entered.
   - Enforces **1 credential = 1 uniform ticket per launch** via deterministic `entryNullifier = Poseidon(secret, launchId)`.
   - Emits an unlinkable `allocationCommitment = Poseidon(secret, launchId, ticketAmount)` for downstream vesting and tax-yield claims.
2. **Native Flap Portal Launch (`launchTaxTokenV2`):**
   - Locks a vanity `...7777` salt via `IPortal.lockSalt` (`0.005 tBNB`), collects uniform test USD tickets (`3 × 500 USD = 1,500 USD`, meeting Flap's exact 50% pool creation floor on BSC Testnet), and invokes `IPortal.launchTaxTokenV2` directly.
   - 50% of supply (500,000 tokens) + 1,500 USD seed the PancakeSwap V2 pool (LP permanently burned by Flap Portal).
   - 50% of supply (500,000 tokens) routes via `DistributionTarget.EXPLICIT` (`IStrategy.initializeDistribution`) directly into `NullcardVestingVault`.
   - 80% of trading tax routes into `NullcardTaxYieldVault` (`pl-v1`), with 20% deflationary burn.
3. **Private Vesting & Tax-Yield Stealth Claims (`stealth_claim.circom`):**
   - Domain-separated nullifiers: `claimNullifier = Poseidon(secret, launchId, vaultDomain, trancheIndex)` where `vaultDomain = 0` (vesting tranches) and `vaultDomain = 1` (tax-yield epochs).
   - Quadratically binds `stealthRecipient` inside the R1CS circuit so neither a relayer nor a mempool front-runner can hijack payouts.
   - Contributors can claim each vesting tranche and each tax-yield epoch to completely separate, fresh, unlinked stealth addresses.

## Architecture

```
Approved Community Credentials (Depth-16 Poseidon Merkle Tree)
            │
            ▼ [credential_entry.circom — 4,602 R1CS constraints]
  NullcardLauncher (lf-v1)  ──► EntryGroth16Verifier.sol (215,512 gas)
     │  • 1 credential = 1 uniform 500 USD ticket
     │  • Rejects replay (NullifierAlreadyUsed) & tampered proofs (InvalidProof)
     │  • Records allocationCommitment = Poseidon(secret, launchId, ticketAmount)
     ▼
  Flap Pool Launch Portal v1.3.0 (0x000042108465206185A077Edc3F3fd2b49060000)
     ├──► Token (...7777) + PancakeSwap V2 Pool (50% supply + 1,500 USD, LP burned)
     ├──► NullcardVestingVault (IStrategy, 50% supply, cliff + 4 tranches, vaultDomain=0)
     └──► NullcardTaxYieldVault (pl-v1, 80% trading tax in USD, epochs, vaultDomain=1)
            │
            ▼ [stealth_claim.circom — 4,447 R1CS constraints]
       ClaimGroth16Verifier.sol (228,806 gas) ──► Fresh Unlinked Stealth Addresses
```

## Verified Metrics (Real Circom 2.2.2 + Live BSC Testnet Fork)

### Circuit Metrics (`circom 2.2.2 --O2`, BN254 Poseidon, Depth 16)

| Circuit | Non-Linear R1CS | Linear | Wires | Public Signals | Phase 1 Ceremony |
|---|---:|---:|---:|---:|---|
| `credential_entry.circom` | **4,602** | 0 | 4,622 | 5 | PSE Perpetual Powers of Tau #80 (`ppot_0080_14.ptau`) |
| `stealth_claim.circom` | **4,447** | 0 | 4,470 | 7 | PSE Perpetual Powers of Tau #80 (`ppot_0080_14.ptau`) |

### Foundry Live-Fork Results (`https://bsc-testnet.publicnode.com`, Chain ID 97)

- **Suite:** `4 passed; 0 failed; 0 skipped` in `3.17s`
- **Flap Portal Version:** `v1.3.0` (`0x000042108465206185A077Edc3F3fd2b49060000`)
- **Fork-Created Flap Token:** `0x578831EcB148DE8F8B73539AB39361b7eB437777`
- **Fork-Created V2 Pool:** `0x3E64233E766EAef753b537e00991f037E3daD193`
- **Real Trading-Tax Revenue Routed to `NullcardTaxYieldVault`:** `37.173735 USD` (`12.391245 USD` paid to fresh stealth address `0x2222...c001`)

### Measured Gas Costs (`forge test --gas-report`)

| Operation | Gas |
|---|---:|
| `EntryGroth16Verifier.verifyProof()` | 215,512 |
| `ClaimGroth16Verifier.verifyProof()` | 228,806 |
| `NullcardLauncher.enterAnonymously()` (median) | 316,627 |
| `NullcardLauncher.executeFlapLaunch()` (full Flap `launchTaxTokenV2`) | 6,109,606 |
| `NullcardVestingVault.claimTrancheToStealth()` (first cold claim) | 424,436 |
| `NullcardTaxYieldVault.snapshotEpoch()` | 98,090 |
| `NullcardTaxYieldVault.claimYieldToStealth()` | 310,157 |

## Honest Security & Privacy Threat Model

- **Hidden by ZK:** Credential secret, Merkle leaf position, and the link between funding wallet, vesting stealth recipient, and tax-yield stealth recipient.
- **Public on-chain:** Uniform ticket size (`500 USD`), participant count (`3`), nullifiers, stealth recipient addresses, and transaction timestamps.
- **Issuer sybil boundary:** Nullcard proves 1 credential = 1 entry per launch, assuming the community credential issuer does not issue multiple credentials to the same individual.
- **Trusted setup:** Phase 1 uses the public 80-participant PSE Perpetual Powers of Tau (`ppot_0080_14.ptau`); Phase 2 circuit keys use a single-contributor development setup for testnet/hackathon and would require a multi-party Phase 2 ceremony for mainnet.
- **Allocation root submission:** In v1, the launcher creator submits `allocationRoot` at launch (verifiable off-chain against the public on-chain `allocationCommitments[]` array); v2 can upgrade to an on-chain incremental Poseidon tree (LeanIMT).
- **Mainnet Flap enablement:** On BNB Chain mainnet, Flap must audit and enable both `lf-v1` and `pl-v1` factories before public launches.

## Reproduce Locally

```bash
# 1. Install dependencies & build circuits + Solidity verifiers
npm install
npm run circuits:build
npm run fixtures:generate

# 2. Run live BSC Testnet fork test suite with gas report
forge test --match-contract NullcardBSCTestForkTest --gas-report -vv

# 3. Deploy to live BSC Testnet (requires >= 0.05 tBNB)
PRIVATE_KEY=0x... forge script script/DeployLiveTestnet.s.sol:DeployLiveTestnet \
  --rpc-url https://bsc-testnet.publicnode.com --broadcast
```

## License

MIT — see `LICENSE`.
