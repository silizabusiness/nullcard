<p align="center"><img src="media/readme-hero.jpg" alt="Nullcard live workbench: ZK anonymous-credential fair launch on Flap" width="100%"></p>

<p align="center"><strong>Anonymous credential entry, private nullifier vesting and stealth tax-yield claims, with real Groth16 proofs verified on BSC Testnet.</strong></p>

<p align="center">
  <a href="https://silizabusiness.github.io/nullcard/"><img src="https://img.shields.io/badge/Live_demo-0ea5e9?style=for-the-badge" alt="Live demo"></a>
  <a href="https://github.com/silizabusiness/nullcard/releases/download/v1.0.0/nullcard-demo-v1.mp4"><img src="https://img.shields.io/badge/Video-Watch_demo_MP4-e11d48?style=for-the-badge" alt="Demo video"></a>
  <a href="https://testnet.bscscan.com/address/0xEfC0737ba9Cd367a9858909f2EB260eB7Dd10412"><img src="https://img.shields.io/badge/Groth16_verifier-10b981?style=for-the-badge" alt="Groth16 verifier"></a>
  <a href="https://testnet.bscscan.com/tx/0xa7b6088505288f82c855c7283e8c9205b177987fb0e38f2f03f1a1d90a1327c3"><img src="https://img.shields.io/badge/Flap_launch-f0b90b?style=for-the-badge" alt="Flap launch"></a>
</p>

**Demo video:** [https://github.com/silizabusiness/nullcard/releases/download/v1.0.0/nullcard-demo-v1.mp4](https://github.com/silizabusiness/nullcard/releases/download/v1.0.0/nullcard-demo-v1.mp4)

### Verify in 30 seconds

| # | Check | Open | What you should see |
|---|---|---|---|
| 1 | Live workbench | [silizabusiness.github.io/nullcard](https://silizabusiness.github.io/nullcard/) | Credential desk, anonymous gate, Flap portal launch, vesting and tax-yield stealth claims, evidence and threat model |
| 2 | EntryGroth16Verifier on BSC Testnet | [0xEfC0…0412](https://testnet.bscscan.com/address/0xEfC0737ba9Cd367a9858909f2EB260eB7Dd10412) | The deployed Groth16 verifier for anonymous credential entry |
| 3 | Anonymous Groth16 entry #0 | [tx 0x7c1b…9d1b](https://testnet.bscscan.com/tx/0x7c1b784c40c70d6aa30ca348dce44263336927644190e2d0b226bd421b5f9d1b) | A successful (status 0x1) anonymous entry verified on-chain |
| 4 | Real Flap launch (`launchTaxTokenV2`) | [tx 0xa7b6…7c3](https://testnet.bscscan.com/tx/0xa7b6088505288f82c855c7283e8c9205b177987fb0e38f2f03f1a1d90a1327c3) | The launch executed through Flap Pool Launch Portal, creating the …7777 token |
| 5 | Private vesting claim to a stealth address | [tx 0x28ad…a6f2](https://testnet.bscscan.com/tx/0x28ade40dbd831410af035ee6444a25c5815e97896c7d00ce3a7c68304842a6f2) | 41,666.666667 NULLC paid to the fresh stealth address 0x1111…A001 |
| 6 | Private tax-yield claim to a stealth address | [tx 0x8e06…9d8f](https://testnet.bscscan.com/tx/0x8e06c2360d48318cc53cb42d47fa138ed9902e0d50ec27294e4f174cbb5e9d8f) | 12.391245 USD of trading-tax yield paid to the fresh stealth address 0x2222…C001 |
| 7 | Full deployment record | [deployments/bsc-testnet.json](https://github.com/silizabusiness/nullcard/blob/main/deployments/bsc-testnet.json) | All 21 live transactions with BscScan links |
| 8 | Pitch deck (PDF) | [nullcard-pitch-deck.pdf](https://silizabusiness.github.io/nullcard/profile/nullcard-pitch-deck.pdf) | The submission deck |

---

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

## Live BSC Testnet Deployment (Chain ID 97)

The full Nullcard lifecycle was broadcast to live BNB Smart Chain Testnet on 28 Dec 2026, using legacy transactions at **0.1 gwei**. All **21** receipts returned status `0x1`. Machine-readable record: [`deployments/bsc-testnet.json`](deployments/bsc-testnet.json).

- **Deployer:** [`0x5B99Ad394FDCFbbB69692c8743fD3f16aa46A94D`](https://testnet.bscscan.com/address/0x5B99Ad394FDCFbbB69692c8743fD3f16aa46A94D)
- **Live Flap token (...7777):** [`0x1f71A04453C0919152d2Fa47fa9f072bd5ed7777`](https://testnet.bscscan.com/address/0x1f71A04453C0919152d2Fa47fa9f072bd5ed7777) — `Nullcard Protocol` / `NULLC`
- **Cliff used for the live stealth claim:** 30 seconds
- **Vesting stealth payout:** `41,666.666667 NULLC` to [`0x111100000000000000000000000000000000A001`](https://testnet.bscscan.com/address/0x111100000000000000000000000000000000A001)
- **Trading tax accrued in `NullcardTaxYieldVault`:** `37.173735 USD`
- **Tax-yield stealth payout:** `12.391245 USD` to [`0x222200000000000000000000000000000000C001`](https://testnet.bscscan.com/address/0x222200000000000000000000000000000000C001)
- **Cost:** `0.0020646633 tBNB` gas + `0.005 tBNB` Flap salt lock = `0.0070646633 tBNB`. Remaining deployer balance: `0.00293640695 tBNB`.

### Live contract addresses

| Contract | Address |
|---|---|
| EntryGroth16Verifier | [`0xEfC0737ba9Cd367a9858909f2EB260eB7Dd10412`](https://testnet.bscscan.com/address/0xEfC0737ba9Cd367a9858909f2EB260eB7Dd10412) |
| ClaimGroth16Verifier | [`0x079d4000aA51ba0728c127791955Fc07954d0303`](https://testnet.bscscan.com/address/0x079d4000aA51ba0728c127791955Fc07954d0303) |
| NullcardLauncherFactory (lf-v1) | [`0x2f4E8934F98F54b886a6F0D8448Cc09f9b7dAE6A`](https://testnet.bscscan.com/address/0x2f4E8934F98F54b886a6F0D8448Cc09f9b7dAE6A) |
| NullcardVaultFactory (pl-v1) | [`0x0f95A81748C2499F8C4C515D371F700Fd1b1BE16`](https://testnet.bscscan.com/address/0x0f95A81748C2499F8C4C515D371F700Fd1b1BE16) |
| NullcardLauncher | [`0xAEdbE6EB66c816734326c8bd2A6258B399ffbfaD`](https://testnet.bscscan.com/address/0xAEdbE6EB66c816734326c8bd2A6258B399ffbfaD) |
| Flap token (...7777) | [`0x1f71A04453C0919152d2Fa47fa9f072bd5ed7777`](https://testnet.bscscan.com/address/0x1f71A04453C0919152d2Fa47fa9f072bd5ed7777) |
| PancakeSwap V2 pool | [`0x81aDEBc73372EB0D7452F61114c2D2D76bf4fb71`](https://testnet.bscscan.com/address/0x81aDEBc73372EB0D7452F61114c2D2D76bf4fb71) |
| NullcardVestingVault | [`0x55d39AB4A347c26e532E833E246ACAcA26f088DC`](https://testnet.bscscan.com/address/0x55d39AB4A347c26e532E833E246ACAcA26f088DC) |
| NullcardTaxYieldVault | [`0xF98feA435A0655751e1ADC5359775D573945103C`](https://testnet.bscscan.com/address/0xF98feA435A0655751e1ADC5359775D573945103C) |
| Flap TaxProcessor | [`0xB44F9e4365F5bC5F6e957324B15A82AFA32915B4`](https://testnet.bscscan.com/address/0xB44F9e4365F5bC5F6e957324B15A82AFA32915B4) |

### Live transactions

| Step | BscScan Testnet | Gas |
|---|---|---:|
| Deploy EntryGroth16Verifier | [`0xd0f364f93b7e900a513dc643629e0581a045e99181ab8da525416c9589a0ab51`](https://testnet.bscscan.com/tx/0xd0f364f93b7e900a513dc643629e0581a045e99181ab8da525416c9589a0ab51) | 425,900 |
| Deploy ClaimGroth16Verifier | [`0xe34f9ad3049835082038cbf27b7b0519bbb862f460b03419d516b9a3aa4520dc`](https://testnet.bscscan.com/tx/0xe34f9ad3049835082038cbf27b7b0519bbb862f460b03419d516b9a3aa4520dc) | 466,102 |
| Deploy NullcardLauncherFactory (lf-v1) | [`0x931f330db37b930ef57eb5bfb0e807bdc3257da3cb7a1329dc4a90786ffe2768`](https://testnet.bscscan.com/tx/0x931f330db37b930ef57eb5bfb0e807bdc3257da3cb7a1329dc4a90786ffe2768) | 5,591,404 |
| Deploy NullcardVaultFactory (pl-v1) | [`0xcee707a0afab273b9d4424151441de2321d3478cb8cd6559127f914b7c2e8f7d`](https://testnet.bscscan.com/tx/0xcee707a0afab273b9d4424151441de2321d3478cb8cd6559127f914b7c2e8f7d) | 4,360,652 |
| Pair vault factory with launcher factory | [`0x9ef2095f0aa1fd932fb9cd3c415d600246a8bd2b10d54e1954382bd9cf1d32f4`](https://testnet.bscscan.com/tx/0x9ef2095f0aa1fd932fb9cd3c415d600246a8bd2b10d54e1954382bd9cf1d32f4) | 45,211 |
| Portal.newLauncher + lock vanity ...7777 salt (0.005 tBNB) | [`0x1e0c8d6d610eea51fb030b3303a9cf7979041b9538751fb3610cf7525533fdb0`](https://testnet.bscscan.com/tx/0x1e0c8d6d610eea51fb030b3303a9cf7979041b9538751fb3610cf7525533fdb0) | 725,343 |
| Mint 1,500 test USD | [`0xc83555e89a5f6143b819e8f9bf194f4e9ddb571a4333db119607edfa66b8ea56`](https://testnet.bscscan.com/tx/0xc83555e89a5f6143b819e8f9bf194f4e9ddb571a4333db119607edfa66b8ea56) | 51,202 |
| Approve launcher to spend test USD | [`0xcc7d78617c6730a3d17a1f98ceab9ec35e1c9a0b72c72406f4b32087ba6df254`](https://testnet.bscscan.com/tx/0xcc7d78617c6730a3d17a1f98ceab9ec35e1c9a0b72c72406f4b32087ba6df254) | 46,247 |
| Anonymous Groth16 entry #0 | [`0x7c1b784c40c70d6aa30ca348dce44263336927644190e2d0b226bd421b5f9d1b`](https://testnet.bscscan.com/tx/0x7c1b784c40c70d6aa30ca348dce44263336927644190e2d0b226bd421b5f9d1b) | 404,759 |
| Anonymous Groth16 entry #1 | [`0x43b38f8592480fcdfcd3631d03c31422f339d2379ae9dad10a60367812ccf3de`](https://testnet.bscscan.com/tx/0x43b38f8592480fcdfcd3631d03c31422f339d2379ae9dad10a60367812ccf3de) | 353,471 |
| Anonymous Groth16 entry #2 | [`0x55c1b237262e930bff03986ee812d242bf0381b0bcb19799383fea672b1e2ffc`](https://testnet.bscscan.com/tx/0x55c1b237262e930bff03986ee812d242bf0381b0bcb19799383fea672b1e2ffc) | 343,859 |
| executeFlapLaunch → real launchTaxTokenV2 | [`0xa7b6088505288f82c855c7283e8c9205b177987fb0e38f2f03f1a1d90a1327c3`](https://testnet.bscscan.com/tx/0xa7b6088505288f82c855c7283e8c9205b177987fb0e38f2f03f1a1d90a1327c3) | 5,945,314 |
| Private vesting claim to stealth 0x1111…A001 | [`0x28ade40dbd831410af035ee6444a25c5815e97896c7d00ce3a7c68304842a6f2`](https://testnet.bscscan.com/tx/0x28ade40dbd831410af035ee6444a25c5815e97896c7d00ce3a7c68304842a6f2) | 424,436 |
| Mint test USD for trading | [`0xc2aef7db4638115d1a3a1573b07d8eef1bd9ce78c9d92787c6f7706649ee0b76`](https://testnet.bscscan.com/tx/0xc2aef7db4638115d1a3a1573b07d8eef1bd9ce78c9d92787c6f7706649ee0b76) | 51,214 |
| Approve PancakeSwap V2 router | [`0xe52c980a9371a6e3925e508e645b76e71a3adf1372cd6fd7a31f9c14a9798c58`](https://testnet.bscscan.com/tx/0xe52c980a9371a6e3925e508e645b76e71a3adf1372cd6fd7a31f9c14a9798c58) | 46,259 |
| Buy NULLC (trading tax) | [`0x0249b8ef0953f2bacf4967685d0809bbe7ec412c9e83e3e4203aa02fdc3e4849`](https://testnet.bscscan.com/tx/0x0249b8ef0953f2bacf4967685d0809bbe7ec412c9e83e3e4203aa02fdc3e4849) | 263,463 |
| Approve NULLC for sell | [`0xe00608ea19ef8815014f0f0a6f6a67b7c6342e5c38cada9fafb2bdcd8e97960c`](https://testnet.bscscan.com/tx/0xe00608ea19ef8815014f0f0a6f6a67b7c6342e5c38cada9fafb2bdcd8e97960c) | 48,843 |
| Sell NULLC (trading tax) | [`0x2a1f35046ded1c9be7f6dc371773eb80d7a7c8611549efd5c6930ee177bdea19`](https://testnet.bscscan.com/tx/0x2a1f35046ded1c9be7f6dc371773eb80d7a7c8611549efd5c6930ee177bdea19) | 419,770 |
| TaxProcessor.dispatch → NullcardTaxYieldVault | [`0xee2fe45955b4d71d2e5ab1ca3853bd2e1b1cc8fc8a7cd58f56e4e8bd98697b05`](https://testnet.bscscan.com/tx/0xee2fe45955b4d71d2e5ab1ca3853bd2e1b1cc8fc8a7cd58f56e4e8bd98697b05) | 157,200 |
| snapshotEpoch (seal epoch 0) | [`0x1490ff91888d5bbe8e31c7e15e9640f4b46b8af4f8a4b84a523a4f010d8393f1`](https://testnet.bscscan.com/tx/0x1490ff91888d5bbe8e31c7e15e9640f4b46b8af4f8a4b84a523a4f010d8393f1) | 128,854 |
| Private tax-yield claim to stealth 0x2222…C001 | [`0x8e06c2360d48318cc53cb42d47fa138ed9902e0d50ec27294e4f174cbb5e9d8f`](https://testnet.bscscan.com/tx/0x8e06c2360d48318cc53cb42d47fa138ed9902e0d50ec27294e4f174cbb5e9d8f) | 347,130 |

## Verified Metrics (Real Circom 2.2.2 + BSC Testnet Fork Suite)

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

# 3. Deploy to live BSC Testnet (the recorded live run used 0.1 gwei and about 0.0071 tBNB including the 0.005 tBNB salt lock)
PRIVATE_KEY=0x... forge script script/DeployLiveTestnet.s.sol:DeployLiveTestnet \
  --rpc-url https://bsc-testnet.publicnode.com --broadcast
```

## License

MIT — see `LICENSE`.
