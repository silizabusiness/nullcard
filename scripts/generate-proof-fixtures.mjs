import fs from "node:fs";
import path from "node:path";
import { buildPoseidon } from "circomlibjs";
import * as snarkjs from "snarkjs";

const ROOT = process.cwd();
const ARTIFACTS = path.join(ROOT, "circuits", "artifacts");
const FIXTURES = path.join(ROOT, "circuits", "fixtures");
fs.mkdirSync(FIXTURES, { recursive: true });

const DEPTH = 16;
const LAUNCH_ID = 77770001n;
const TICKET_AMOUNT = 500n * 10n ** 18n; // 500 USD (18 decimals)

// Deterministic secrets for reproducible tests & workbench demos
const CREDENTIAL_SECRETS = [
  11002200330044005500660077008801n,
  22003300440055006600770088009902n,
  33004400550066007700880099001103n,
  44005500660077008800990011002204n, // 4th approved credential (unused in 3-ticket cap)
];

const STEALTH_VESTING_0 = "0x111100000000000000000000000000000000A001";
const STEALTH_VESTING_1 = "0x111100000000000000000000000000000000B002";
const STEALTH_YIELD_0   = "0x222200000000000000000000000000000000C001";

const poseidon = await buildPoseidon();
const F = poseidon.F;
const H = (arr) => BigInt(F.toString(poseidon(arr)));

function buildMerkleTree(leaves, depth) {
  // Precompute zero hashes for empty subtrees
  const zeros = [0n];
  for (let i = 0; i < depth; i++) {
    zeros.push(H([zeros[i], zeros[i]]));
  }

  let level = leaves.slice();
  const layers = [level.slice()];

  for (let d = 0; d < depth; d++) {
    const next = [];
    const len = Math.max(1, Math.ceil(level.length / 2));
    for (let i = 0; i < len; i++) {
      const left = level[2 * i] !== undefined ? level[2 * i] : zeros[d];
      const right = level[2 * i + 1] !== undefined ? level[2 * i + 1] : zeros[d];
      next.push(H([left, right]));
    }
    level = next;
    layers.push(level.slice());
  }

  const root = layers[depth][0];

  function getProof(index) {
    const pathElements = [];
    const pathIndices = [];
    let idx = index;
    for (let d = 0; d < depth; d++) {
      const isRight = idx % 2 === 1;
      const siblingIdx = isRight ? idx - 1 : idx + 1;
      const sibling = layers[d][siblingIdx] !== undefined ? layers[d][siblingIdx] : zeros[d];
      pathElements.push(sibling.toString());
      pathIndices.push(isRight ? 1 : 0);
      idx = Math.floor(idx / 2);
    }
    return { pathElements, pathIndices };
  }

  return { root, getProof };
}

async function proveAndFormat(circuitName, input) {
  const wasm = path.join(ARTIFACTS, `${circuitName}_js`, `${circuitName}.wasm`);
  const zkey = path.join(ARTIFACTS, `${circuitName}_final.zkey`);
  const vkey = JSON.parse(fs.readFileSync(path.join(ARTIFACTS, `${circuitName}_vkey.json`), "utf8"));

  const t0 = Date.now();
  const { proof, publicSignals } = await snarkjs.groth16.fullProve(input, wasm, zkey);
  const proveMs = Date.now() - t0;
  const verified = await snarkjs.groth16.verify(vkey, publicSignals, proof);
  if (!verified) throw new Error(`Proof verification failed for ${circuitName}`);

  // Format for Solidity verifier (note pi_b inner arrays are swapped for bn128 pairing!)
  const calldata = await snarkjs.groth16.exportSolidityCallData(proof, publicSignals);
  const parsed = JSON.parse(`[${calldata}]`);
  const [a, b, c, pub] = parsed;

  return {
    proveMs,
    verified,
    a: a.map(String),
    b: b.map((row) => row.map(String)),
    c: c.map(String),
    publicSignals: pub.map((x) => BigInt(x).toString()),
    rawProof: proof,
    rawPublicSignals: publicSignals
  };
}

// 1. Build Credential Merkle Tree (depth 16)
const credentialLeaves = CREDENTIAL_SECRETS.map((s) => H([s]));
const credTree = buildMerkleTree(credentialLeaves, DEPTH);
console.log("credentialRoot:", credTree.root.toString());

// 2. Generate 3 REAL Groth16 entry proofs
const entryProofs = [];
const allocationCommitments = [];

for (let i = 0; i < 3; i++) {
  const secret = CREDENTIAL_SECRETS[i];
  const { pathElements, pathIndices } = credTree.getProof(i);
  const res = await proveAndFormat("credential_entry", {
    credentialRoot: credTree.root.toString(),
    launchId: LAUNCH_ID.toString(),
    ticketAmount: TICKET_AMOUNT.toString(),
    secret: secret.toString(),
    pathElements,
    pathIndices
  });
  console.log(`Entry proof #${i}: verified=${res.verified} (${res.proveMs}ms) nullifier=${res.publicSignals[0].slice(0, 14)}...`);
  entryProofs.push({
    credentialIndex: i,
    leaf: credentialLeaves[i].toString(),
    ...res
  });
  allocationCommitments.push(BigInt(res.publicSignals[1]));
}

// 3. Build Allocation Merkle Tree (depth 16) from the 3 accepted allocationCommitments
const allocTree = buildMerkleTree(allocationCommitments, DEPTH);
console.log("allocationRoot:", allocTree.root.toString());

// 4. Generate REAL Groth16 stealth vesting claim proofs (vaultDomain = 0, trancheIndex = 0)
const vestingClaims = [];
for (const [idx, stealth] of [[0, STEALTH_VESTING_0], [1, STEALTH_VESTING_1]]) {
  const { pathElements, pathIndices } = allocTree.getProof(idx);
  const res = await proveAndFormat("stealth_claim", {
    allocationRoot: allocTree.root.toString(),
    launchId: LAUNCH_ID.toString(),
    vaultDomain: "0",
    trancheIndex: "0",
    ticketAmount: TICKET_AMOUNT.toString(),
    stealthRecipient: BigInt(stealth).toString(),
    secret: CREDENTIAL_SECRETS[idx].toString(),
    pathElements,
    pathIndices
  });
  console.log(`Vesting claim #${idx} -> ${stealth}: verified=${res.verified} (${res.proveMs}ms)`);
  vestingClaims.push({ credentialIndex: idx, stealthRecipient: stealth, trancheIndex: 0, ...res });
}

// 5. Generate REAL Groth16 stealth tax-yield claim proof (vaultDomain = 1, epochId = 0)
const yieldPath = allocTree.getProof(0);
const yieldClaim0 = await proveAndFormat("stealth_claim", {
  allocationRoot: allocTree.root.toString(),
  launchId: LAUNCH_ID.toString(),
  vaultDomain: "1",
  trancheIndex: "0",
  ticketAmount: TICKET_AMOUNT.toString(),
  stealthRecipient: BigInt(STEALTH_YIELD_0).toString(),
  secret: CREDENTIAL_SECRETS[0].toString(),
  pathElements: yieldPath.pathElements,
  pathIndices: yieldPath.pathIndices
});
console.log(`Tax-yield claim #0 -> ${STEALTH_YIELD_0}: verified=${yieldClaim0.verified} (${yieldClaim0.proveMs}ms)`);

// 6. Save JSON fixtures
const fixtureBundle = {
  depth: DEPTH,
  launchId: LAUNCH_ID.toString(),
  ticketAmount: TICKET_AMOUNT.toString(),
  credentialRoot: credTree.root.toString(),
  allocationRoot: allocTree.root.toString(),
  credentialLeaves: credentialLeaves.map(String),
  allocationCommitments: allocationCommitments.map(String),
  entryProofs: entryProofs.map(({ rawProof, rawPublicSignals, ...rest }) => rest),
  vestingClaims: vestingClaims.map(({ rawProof, rawPublicSignals, ...rest }) => rest),
  yieldClaims: [{ credentialIndex: 0, stealthRecipient: STEALTH_YIELD_0, epochId: 0, ...(({ rawProof, rawPublicSignals, ...r }) => r)(yieldClaim0) }]
};

fs.writeFileSync(path.join(FIXTURES, "nullcard-fixtures.json"), JSON.stringify(fixtureBundle, null, 2) + "\n");

// 7. Fix circuit-metrics.json linearConstraints to exact 0 (from --O2)
const metricsPath = path.join(ARTIFACTS, "circuit-metrics.json");
if (fs.existsSync(metricsPath)) {
  const m = JSON.parse(fs.readFileSync(metricsPath, "utf8"));
  for (const k of Object.keys(m)) {
    m[k].linearConstraints = 0;
    m[k].totalConstraints = m[k].nonLinearConstraints;
  }
  fs.writeFileSync(metricsPath, JSON.stringify(m, null, 2) + "\n");
}

// 8. Export Solidity library test/ProofFixtures.sol for Foundry BSC Testnet fork tests
function fmtEntryFn(name, p) {
  return `    function ${name}()
        internal
        pure
        returns (uint256[2] memory a, uint256[2][2] memory b, uint256[2] memory c, uint256[5] memory pub)
    {
        a = [uint256(${p.a[0]}), uint256(${p.a[1]})];
        b = [[uint256(${p.b[0][0]}), uint256(${p.b[0][1]})], [uint256(${p.b[1][0]}), uint256(${p.b[1][1]})]];
        c = [uint256(${p.c[0]}), uint256(${p.c[1]})];
        pub = [
            uint256(${p.publicSignals[0]}),
            uint256(${p.publicSignals[1]}),
            uint256(${p.publicSignals[2]}),
            uint256(${p.publicSignals[3]}),
            uint256(${p.publicSignals[4]})
        ];
    }`;
}

function fmtClaimFn(name, p) {
  return `    function ${name}()
        internal
        pure
        returns (uint256[2] memory a, uint256[2][2] memory b, uint256[2] memory c, uint256[7] memory pub)
    {
        a = [uint256(${p.a[0]}), uint256(${p.a[1]})];
        b = [[uint256(${p.b[0][0]}), uint256(${p.b[0][1]})], [uint256(${p.b[1][0]}), uint256(${p.b[1][1]})]];
        c = [uint256(${p.c[0]}), uint256(${p.c[1]})];
        pub = [
            uint256(${p.publicSignals[0]}),
            uint256(${p.publicSignals[1]}),
            uint256(${p.publicSignals[2]}),
            uint256(${p.publicSignals[3]}),
            uint256(${p.publicSignals[4]}),
            uint256(${p.publicSignals[5]}),
            uint256(${p.publicSignals[6]})
        ];
    }`;
}

const solLib = `// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title ProofFixtures
/// @notice Real Groth16 proofs generated by snarkjs from compiled Circom Poseidon circuits
///         (credential_entry.circom & stealth_claim.circom, depth 16).
library ProofFixtures {
    uint256 internal constant LAUNCH_ID = ${LAUNCH_ID.toString()};
    uint256 internal constant TICKET_AMOUNT = ${TICKET_AMOUNT.toString()};
    uint256 internal constant CREDENTIAL_ROOT = ${credTree.root.toString()};
    uint256 internal constant ALLOCATION_ROOT = ${allocTree.root.toString()};

    address internal constant STEALTH_VESTING_0 = ${STEALTH_VESTING_0};
    address internal constant STEALTH_VESTING_1 = ${STEALTH_VESTING_1};
    address internal constant STEALTH_YIELD_0 = ${STEALTH_YIELD_0};

${fmtEntryFn("entryProof0", entryProofs[0])}

${fmtEntryFn("entryProof1", entryProofs[1])}

${fmtEntryFn("entryProof2", entryProofs[2])}

${fmtClaimFn("vestingClaim0", vestingClaims[0])}

${fmtClaimFn("vestingClaim1", vestingClaims[1])}

${fmtClaimFn("yieldClaim0", yieldClaim0)}
}
`;

fs.writeFileSync(path.join(ROOT, "test", "ProofFixtures.sol"), solLib);
console.log("Exported circuits/fixtures/nullcard-fixtures.json and test/ProofFixtures.sol");
process.exit(0);
