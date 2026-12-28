import { execSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";

const ROOT = process.cwd();
const CIRCUITS = path.join(ROOT, "circuits");
const ARTIFACTS = path.join(CIRCUITS, "artifacts");
const VERIFIERS = path.join(ROOT, "src", "verifiers");
const CIRCOM = path.join(ROOT, "bin", "circom");
const SNARKJS = path.join(ROOT, "node_modules", ".bin", "snarkjs");

fs.mkdirSync(ARTIFACTS, { recursive: true });
fs.mkdirSync(VERIFIERS, { recursive: true });

function run(cmd) {
  console.log("$", cmd);
  return execSync(cmd, { stdio: "pipe", encoding: "utf8" });
}

const metrics = {};

// 1. Compile both circuits with --O2
for (const name of ["credential_entry", "stealth_claim"]) {
  const out = run(`${CIRCOM} ${path.join(CIRCUITS, name + ".circom")} --O2 --r1cs --wasm --sym -o ${ARTIFACTS}`);
  console.log(out.trim());
  const nonLinear = Number(out.match(/non-linear constraints:\s*(\d+)/)?.[1] ?? 0);
  const linear = Number(out.match(/linear constraints:\s*(\d+)/)?.[1] ?? 0);
  const pubIn = Number(out.match(/public inputs:\s*(\d+)/)?.[1] ?? 0);
  const pubOut = Number(out.match(/public outputs:\s*(\d+)/)?.[1] ?? 0);
  const privIn = Number(out.match(/private inputs:\s*(\d+)/)?.[1] ?? 0);
  const wires = Number(out.match(/wires:\s*(\d+)/)?.[1] ?? 0);
  metrics[name] = {
    depth: 16,
    nonLinearConstraints: nonLinear,
    linearConstraints: linear,
    totalConstraints: nonLinear + linear,
    wires,
    publicInputs: pubIn,
    publicOutputs: pubOut,
    privateInputs: privIn,
    totalPublicSignals: pubIn + pubOut,
    phase1Ceremony: "PSE Perpetual Powers of Tau #80 (ppot_0080_14.ptau, 2^14 = 16,384 constraints)",
    phase2Ceremony: "Development single-contributor Phase 2 (for testnet/hackathon prototype)"
  };
}

const ptauFinal = path.join(ARTIFACTS, "pot14_final.ptau");
if (!fs.existsSync(ptauFinal)) {
  throw new Error("Missing circuits/artifacts/pot14_final.ptau — download ppot_0080_14.ptau first.");
}

// 2. Groth16 Phase 2 setup + export Solidity verifiers
const configs = [
  { name: "credential_entry", contractName: "EntryGroth16Verifier", outFile: "EntryGroth16Verifier.sol" },
  { name: "stealth_claim", contractName: "ClaimGroth16Verifier", outFile: "ClaimGroth16Verifier.sol" }
];

for (const cfg of configs) {
  const r1cs = path.join(ARTIFACTS, `${cfg.name}.r1cs`);
  const zkey0 = path.join(ARTIFACTS, `${cfg.name}_0000.zkey`);
  const zkeyFinal = path.join(ARTIFACTS, `${cfg.name}_final.zkey`);
  const vkeyPath = path.join(ARTIFACTS, `${cfg.name}_vkey.json`);
  const solRaw = path.join(ARTIFACTS, `${cfg.name}_verifier_raw.sol`);

  console.log(`Running Groth16 setup for ${cfg.name}...`);
  run(`${SNARKJS} groth16 setup ${r1cs} ${ptauFinal} ${zkey0}`);
  run(`${SNARKJS} zkey contribute ${zkey0} ${zkeyFinal} --name="Nullcard ${cfg.name} Phase2" -e="nullcard-phase2-${cfg.name}-2026"`);
  run(`${SNARKJS} zkey export verificationkey ${zkeyFinal} ${vkeyPath}`);
  run(`${SNARKJS} zkey export solidityverifier ${zkeyFinal} ${solRaw}`);

  let sol = fs.readFileSync(solRaw, "utf8");
  sol = sol
    .replace(/pragma solidity >=0\.7\.0 <0\.9\.0;/, "pragma solidity ^0.8.20;")
    .replace(/contract Groth16Verifier/, `contract ${cfg.contractName}`);
  fs.writeFileSync(path.join(VERIFIERS, cfg.outFile), sol);
  console.log(`Exported ${cfg.outFile} (${sol.length} bytes)`);
}

fs.writeFileSync(path.join(ARTIFACTS, "circuit-metrics.json"), JSON.stringify(metrics, null, 2) + "\n");
console.log("Circuit metrics:", JSON.stringify(metrics, null, 2));
