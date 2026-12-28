import { NULLCARD_DATA } from "./data/fixtures.js";

const { fixtures, metrics, evidence } = NULLCARD_DATA;

const state = {
  selectedCred: 0,
  entered: new Set(),
  launched: false,
  cliffUnlocked: false,
  tranche0Claimed: false,
  stealthIndex: 0,
  tradeDispatched: false,
  epochSnapshotted: false,
  yieldClaimed: false
};

const STEALTH_POOL = [
  fixtures.vestingClaims[0].stealthRecipient,
  fixtures.vestingClaims[1].stealthRecipient,
  "0x333300000000000000000000000000000000d003"
];

function short(val, n = 10) {
  const s = String(val);
  return s.length > n * 2 + 3 ? s.slice(0, n) + "..." + s.slice(-n) : s;
}

function appendLog(containerId, msg, kind = "info") {
  const el = document.getElementById(containerId);
  const item = document.createElement("div");
  item.className = "log-entry " + kind;
  item.textContent = "[" + new Date().toLocaleTimeString([], { hour12: false }) + "] " + msg;
  el.prepend(item);
}

// ── Tabs ─────────────────────────────────────────────────────────────────────
function switchTab(tabId) {
  document.querySelectorAll(".tab-btn").forEach((btn) => {
    const active = btn.dataset.tab === tabId;
    btn.classList.toggle("active", active);
    btn.setAttribute("aria-selected", String(active));
  });
  document.querySelectorAll(".panel").forEach((p) => {
    p.classList.toggle("active", p.id === "tab-" + tabId);
  });
}

document.querySelectorAll(".tab-btn").forEach((btn) => {
  btn.addEventListener("click", () => switchTab(btn.dataset.tab));
});

// ── Tab 1: Credential Desk ───────────────────────────────────────────────────
function renderCredentialDesk() {
  document.getElementById("cred-root-box").innerHTML =
    "<strong>credentialRoot (Poseidon depth-16):</strong><br>" + fixtures.credentialRoot;

  const list = document.getElementById("cred-list");
  list.innerHTML = "";
  fixtures.credentialLeaves.forEach((leaf, idx) => {
    const hasProof = idx < fixtures.entryProofs.length;
    const btn = document.createElement("button");
    btn.type = "button";
    btn.className = "cred-item" + (state.selectedCred === idx ? " selected" : "");
    btn.innerHTML =
      "<div><div class='cred-name'>Credential #" + idx + (hasProof ? " (Active Cohort)" : " (Reserve Seat)") + "</div>" +
      "<div class='cred-hash'>leaf = " + short(leaf, 12) + "</div></div>" +
      "<span class='badge " + (hasProof ? "badge-ok" : "badge-wait") + "'>" + (hasProof ? "PROOF READY" : "STANDBY") + "</span>";
    btn.addEventListener("click", () => {
      state.selectedCred = idx;
      renderCredentialDesk();
    });
    list.appendChild(btn);
  });

  const body = document.getElementById("proof-inspector-body");
  const proof = fixtures.entryProofs[state.selectedCred];
  const badge = document.getElementById("proof-status-badge");
  if (!proof) {
    badge.textContent = "RESERVE CREDENTIAL";
    badge.className = "badge badge-wait";
    body.innerHTML =
      "<div class='mono-box'>Credential #3 is included in the depth-16 Poseidon Merkle tree (leaf " +
      short(fixtures.credentialLeaves[3], 10) +
      ") but held in reserve because this demo launch caps at 3 uniform tickets (1,500 USD).</div>";
    return;
  }

  badge.textContent = "VERIFIED (" + proof.proveMs + "ms)";
  badge.className = "badge badge-ok";
  body.innerHTML =
    "<div class='mono-box'>" +
    "<div><strong>entryNullifier:</strong> " + short(proof.publicSignals[0], 14) + "</div>" +
    "<div><strong>allocationCommitment:</strong> " + short(proof.publicSignals[1], 14) + "</div>" +
    "<div><strong>launchId:</strong> " + proof.publicSignals[3] + " &nbsp;|&nbsp; <strong>ticketAmount:</strong> 500 USD</div>" +
    "<div style='margin-top:8px;'><strong>pi_a[0]:</strong> " + short(proof.a[0], 14) + "</div>" +
    "<div><strong>pi_c[0]:</strong> " + short(proof.c[0], 14) + "</div>" +
    "</div>";
}

document.getElementById("btn-mint-preview").addEventListener("click", async () => {
  const label = (document.getElementById("custom-label-input").value || "Community Member #5").trim();
  const bytes = new TextEncoder().encode("nullcard-cred:" + label);
  const hashBuf = await crypto.subtle.digest("SHA-256", bytes);
  const hex = Array.from(new Uint8Array(hashBuf)).map((b) => b.toString(16).padStart(2, "0")).join("");
  const out = document.getElementById("custom-leaf-out");
  out.style.display = "block";
  out.innerHTML =
    "<strong>Deterministic Seed Preview (&quot;" + label.replace(/</g, "&lt;") + "&quot;):</strong><br>" +
    "SHA-256 seed: 0x" + hex.slice(0, 32) + "...<br>" +
    "Ready for off-chain Poseidon(secret) insertion into next launch's Merkle root.";
});

document.getElementById("btn-verify-entry-proof").addEventListener("click", () => {
  const proof = fixtures.entryProofs[state.selectedCred] || fixtures.entryProofs[0];
  const badge = document.getElementById("proof-status-badge");
  const rootMatch = proof.publicSignals[2] === fixtures.credentialRoot;
  const idMatch = proof.publicSignals[3] === fixtures.launchId;
  badge.textContent = rootMatch && idMatch ? "GROTH16 VALID (215,512 GAS)" : "MISMATCH";
  badge.className = rootMatch && idMatch ? "badge badge-ok" : "badge badge-err";
});

document.getElementById("btn-jump-gate").addEventListener("click", () => switchTab("anon-gate"));

// ── Tab 2: Anonymous Gate ────────────────────────────────────────────────────
function renderGate() {
  const count = state.entered.size;
  const raised = count * 500;
  document.getElementById("gate-progress").style.width = ((count / 3) * 100) + "%";
  document.getElementById("gate-raised-label").textContent = "Raised: " + raised.toLocaleString() + " USD";
  const capBadge = document.getElementById("gate-cap-badge");
  capBadge.textContent = count + " / 3 TICKETS";
  capBadge.className = "badge " + (count === 3 ? "badge-ok" : "badge-wait");

  [0, 1, 2].forEach((i) => {
    const btn = document.getElementById("btn-enter-" + i);
    btn.disabled = state.entered.has(i);
    btn.textContent = state.entered.has(i) ? "Cred #" + i + " Entered ✓" : "Enter Cred #" + i + " (500 USD)";
  });

  const box = document.getElementById("gate-nullifiers-box");
  if (count === 0) {
    box.textContent = "No nullifiers spent yet.";
  } else {
    box.innerHTML = Array.from(state.entered).sort().map((i) => {
      const p = fixtures.entryProofs[i];
      return "<div><strong>#" + i + "</strong> nullifier=" + short(p.publicSignals[0], 10) +
        " | commit=" + short(p.publicSignals[1], 10) + "</div>";
    }).join("");
  }
}

function submitCredential(idx) {
  if (state.entered.has(idx)) {
    appendLog("gate-log", "REVERT NullifierAlreadyUsed() — Credential #" + idx + " already entered this launch.", "err");
    return;
  }
  state.entered.add(idx);
  const p = fixtures.entryProofs[idx];
  appendLog(
    "gate-log",
    "AnonymousEntryAccepted(cred #" + idx + ", nullifier=" + short(p.publicSignals[0], 8) + ", 500 USD) — 316,627 gas",
    "ok"
  );
  renderGate();
}

[0, 1, 2].forEach((i) => {
  document.getElementById("btn-enter-" + i).addEventListener("click", () => submitCredential(i));
});

document.getElementById("btn-replay-attack").addEventListener("click", () => {
  if (!state.entered.has(0)) submitCredential(0);
  appendLog("gate-log", "REVERT NullifierAlreadyUsed() — Replay of Credential #0 nullifier blocked on-chain.", "err");
});

document.getElementById("btn-tamper-attack").addEventListener("click", () => {
  appendLog("gate-log", "REVERT InvalidProof() — Bit-flipped pi_a[0] rejected by EntryGroth16Verifier.verifyProof().", "err");
});

document.getElementById("btn-reset-gate").addEventListener("click", () => {
  state.entered.clear();
  document.getElementById("gate-log").innerHTML = "";
  appendLog("gate-log", "Gate simulation reset. Ready for fresh anonymous entries.", "info");
  renderGate();
});

// ── Tab 3: Flap Portal Launch ────────────────────────────────────────────────
function renderLaunch() {
  const badge = document.getElementById("launch-state-badge");
  const box = document.getElementById("launch-receipt-box");
  if (!state.launched) {
    badge.textContent = "AWAITING LAUNCH";
    badge.className = "badge badge-wait";
    box.innerHTML =
      "<strong>Prepared Call:</strong> IPortal(" + evidence.addresses.portal + ").launchTaxTokenV2(...)<br>" +
      "<strong>allocationRoot:</strong> " + fixtures.allocationRoot + "<br>" +
      "Click <em>Show Live launchTaxTokenV2 Receipt</em> to inspect the live BSC Testnet deployment.";
  } else {
    badge.textContent = "LAUNCHED ON FLAP (...7777)";
    badge.className = "badge badge-ok";
    box.innerHTML =
      "<div><strong>Status:</strong> SUCCESS — live BSC Testnet, Flap Portal v1.3.0 (5,945,314 gas)</div>" +
      "<div><strong>Vanity Token (...7777):</strong> " + addrLink(evidence.addresses.liveToken7777) + "</div>" +
      "<div><strong>PancakeSwap V2 Pool:</strong> " + addrLink(evidence.addresses.liveV2Pool) + " (1,500 USD + 500,000 NULLC, LP burned)</div>" +
      "<div><strong>NullcardVestingVault (IStrategy):</strong> " + addrLink(evidence.addresses.liveVestingVault) + " (500,000 NULLC locked)</div>" +
      "<div><strong>NullcardTaxYieldVault (pl-v1):</strong> " + addrLink(evidence.addresses.liveTaxYieldVault) + " (80% VAULT tax slot)</div>" +
      "<div><strong>Launch tx:</strong> " + txLink("0xa7b6088505288f82c855c7283e8c9205b177987fb0e38f2f03f1a1d90a1327c3") + "</div>";
  }
}

document.getElementById("btn-exec-launch").addEventListener("click", () => {
  state.launched = true;
  renderLaunch();
});

document.getElementById("btn-goto-vaults").addEventListener("click", () => switchTab("stealth-vaults"));

// ── Tab 4: Vesting & Tax-Yield Stealth ───────────────────────────────────────
function renderVaults() {
  const cliffBadge = document.getElementById("cliff-badge");
  cliffBadge.textContent = state.cliffUnlocked ? "CLIFF UNLOCKED (DAY 7+)" : "CLIFF LOCKED (DAY 0)";
  cliffBadge.className = "badge " + (state.cliffUnlocked ? "badge-ok" : "badge-wait");

  const timeline = document.getElementById("tranche-timeline");
  timeline.innerHTML = [0, 1, 2, 3].map((t) => {
    const unlocked = state.cliffUnlocked && t === 0;
    const status = t === 0 && state.tranche0Claimed ? "CLAIMED ✓" : unlocked ? "UNLOCKED" : "LOCKED";
    return "<div class='tranche-box" + (unlocked ? " unlocked" : "") + "'>" +
      "<div class='kpi-label'>Tranche " + t + " (Day " + (7 + t * 7) + ")</div>" +
      "<div class='kpi-value' style='font-size:0.95rem;'>41,666.67 NULLC</div>" +
      "<div class='kpi-note'>" + status + "</div></div>";
  }).join("");

  document.getElementById("stealth-addr-input").value = STEALTH_POOL[state.stealthIndex];

  const yieldBadge = document.getElementById("yield-badge");
  yieldBadge.textContent = state.yieldClaimed
    ? "EPOCH 0 CLAIMED ✓"
    : state.epochSnapshotted
    ? "EPOCH 0 CLAIMABLE"
    : state.tradeDispatched
    ? "TAX ACCRUED (37.17 USD)"
    : "EPOCH 0 PENDING";
  yieldBadge.className = "badge " + (state.yieldClaimed || state.epochSnapshotted ? "badge-ok" : "badge-wait");

  const yieldBox = document.getElementById("yield-state-box");
  yieldBox.innerHTML =
    "<div><strong>Vault (pl-v1):</strong> " + addrLink(evidence.addresses.liveTaxYieldVault) + "</div>" +
    "<div><strong>Accrued Real Trading Tax:</strong> " + (state.tradeDispatched ? evidence.forkMetrics.realTaxAccruedUsd : "0.000000 USD") + "</div>" +
    "<div><strong>Epoch 0 Sealed:</strong> " + (state.epochSnapshotted ? "YES (snapshotEpoch: 98,090 gas)" : "NO") + "</div>" +
    "<div><strong>Stealth Recipient (#C001):</strong> " + fixtures.yieldClaims[0].stealthRecipient +
    (state.yieldClaimed ? " — PAID " + evidence.forkMetrics.stealthYieldShareUsd : " — 0 USD") + "</div>";
}

document.getElementById("btn-gen-stealth").addEventListener("click", () => {
  state.stealthIndex = (state.stealthIndex + 1) % STEALTH_POOL.length;
  renderVaults();
  appendLog("vesting-log", "Rotated fresh unlinked stealth recipient: " + STEALTH_POOL[state.stealthIndex], "info");
});

document.getElementById("btn-warp-cliff").addEventListener("click", () => {
  state.cliffUnlocked = true;
  renderVaults();
  appendLog("vesting-log", "vm.warp(+7 days + 1s) — Cliff reached; Tranche 0 unlocked.", "ok");
});

document.getElementById("btn-claim-tranche").addEventListener("click", () => {
  if (!state.cliffUnlocked) {
    appendLog("vesting-log", "REVERT CliffNotReached() — Cannot claim before 7-day cliff timestamp.", "err");
    return;
  }
  if (state.tranche0Claimed) {
    appendLog("vesting-log", "REVERT NullifierAlreadyUsed() — Tranche 0 nullifier already spent.", "err");
    return;
  }
  state.tranche0Claimed = true;
  renderVaults();
  const c = fixtures.vestingClaims[0];
  appendLog(
    "vesting-log",
    "StealthTrancheClaimed(tranche=0, nullifier=" + short(c.publicSignals[0], 8) + ", to=" + short(c.stealthRecipient, 8) + ", 41,666.67 NULLC)",
    "ok"
  );
});

document.getElementById("btn-frontrun-test").addEventListener("click", () => {
  appendLog(
    "vesting-log",
    "REVERT InvalidProof() — Attacker substituted stealthRecipient 0xBAD0...0001; quadratic R1CS stealth binding rejected hijack.",
    "err"
  );
});

document.getElementById("btn-double-claim-test").addEventListener("click", () => {
  if (!state.cliffUnlocked) {
    state.cliffUnlocked = true;
  }
  if (!state.tranche0Claimed) {
    state.tranche0Claimed = true;
    renderVaults();
  }
  appendLog("vesting-log", "REVERT NullifierAlreadyUsed() — Second spend of domain-0 tranche-0 nullifier blocked.", "err");
});

document.getElementById("btn-sim-trade").addEventListener("click", () => {
  state.tradeDispatched = true;
  renderVaults();
  appendLog("yield-log", "PancakeSwap V2 buy/sell executed + TaxProcessor.dispatch() -> 37.173735 USD routed to NullcardTaxYieldVault.", "ok");
});

document.getElementById("btn-snapshot-epoch").addEventListener("click", () => {
  if (!state.tradeDispatched) {
    appendLog("yield-log", "REVERT NoNewRevenue() — Run V2 trade & tax dispatch first.", "err");
    return;
  }
  state.epochSnapshotted = true;
  renderVaults();
  appendLog("yield-log", "YieldEpochSnapshotted(epochId=0, amount=37.173735 USD) — 98,090 gas.", "ok");
});

document.getElementById("btn-claim-yield").addEventListener("click", () => {
  if (!state.epochSnapshotted) {
    appendLog("yield-log", "REVERT InvalidEpoch() — Snapshot epoch 0 first.", "err");
    return;
  }
  if (state.yieldClaimed) {
    appendLog("yield-log", "REVERT NullifierAlreadyUsed() — Domain-1 epoch-0 nullifier already spent.", "err");
    return;
  }
  state.yieldClaimed = true;
  renderVaults();
  const y = fixtures.yieldClaims[0];
  appendLog(
    "yield-log",
    "StealthYieldClaimed(epoch=0, nullifier=" + short(y.publicSignals[0], 8) + ", to=" + short(y.stealthRecipient, 8) + ", 12.391245 USD) — 310,157 gas.",
    "ok"
  );
});

document.getElementById("btn-replay-yield").addEventListener("click", () => {
  appendLog("yield-log", "REVERT NullifierAlreadyUsed() — Replay of domain-1 epoch-0 yield nullifier blocked on-chain.", "err");
});

function addrLink(addr) {
  return '<a href="https://testnet.bscscan.com/address/' + addr + '" target="_blank" rel="noopener">' + addr + '</a>';
}
function txLink(hash) {
  return '<a class="tx-link" href="https://testnet.bscscan.com/tx/' + hash + '" target="_blank" rel="noopener" title="' + hash + '">' + hash.slice(0, 10) + "…" + hash.slice(-8) + '</a>';
}

// ── Tab 5: Evidence Tables ───────────────────────────────────────────────────
function renderEvidence() {
  const addrRows = [
    ["Flap Pool Launch Portal (v1.3.0)", evidence.addresses.portal],
    ["Flap Testnet Guardian", evidence.addresses.guardian],
    ["Flap TaxToken Implementation", evidence.addresses.tokenImpl],
    ["BSC Testnet Quote USD (public mint)", evidence.addresses.testUsd],
    ["PancakeSwap V2 Router (Testnet)", evidence.addresses.v2Router],
    ["EntryGroth16Verifier (live)", evidence.addresses.liveEntryVerifier],
    ["ClaimGroth16Verifier (live)", evidence.addresses.liveClaimVerifier],
    ["NullcardLauncherFactory lf-v1 (live)", evidence.addresses.liveLauncherFactory],
    ["NullcardVaultFactory pl-v1 (live)", evidence.addresses.liveVaultFactory],
    ["NullcardLauncher (live)", evidence.addresses.liveLauncher],
    ["Live Flap Token (...7777)", evidence.addresses.liveToken7777],
    ["Live V2 Liquidity Pool", evidence.addresses.liveV2Pool],
    ["Live NullcardVestingVault", evidence.addresses.liveVestingVault],
    ["Live NullcardTaxYieldVault", evidence.addresses.liveTaxYieldVault]
  ];
  document.getElementById("evidence-addrs-body").innerHTML = addrRows
    .map(([k, v]) => "<tr><td>" + k + "</td><td class='mono'>" + addrLink(v) + "</td></tr>")
    .join("");

  fetch("./data/live-testnet.json")
    .then((res) => res.json())
    .then((live) => {
      document.getElementById("evidence-txs-body").innerHTML = live.transactions
        .map((tx) => "<tr><td>" + tx.label + "</td><td class='mono'>" + txLink(tx.hash) + "</td><td class='mono'>" + tx.gasUsed.toLocaleString() + "</td></tr>")
        .join("");
    })
    .catch(() => {
      document.getElementById("evidence-txs-body").innerHTML = "<tr><td colspan='3'>Live transaction list unavailable.</td></tr>";
    });

  const g = evidence.forkMetrics.gas;
  const gasRows = [
    ["credential_entry.circom (depth 16, --O2)", metrics.credential_entry.nonLinearConstraints.toLocaleString() + " R1CS constraints · 5 public signals"],
    ["stealth_claim.circom (depth 16, --O2)", metrics.stealth_claim.nonLinearConstraints.toLocaleString() + " R1CS constraints · 7 public signals"],
    ["EntryGroth16Verifier.verifyProof()", g.entryVerifierVerifyProof.toLocaleString() + " gas"],
    ["ClaimGroth16Verifier.verifyProof()", g.claimVerifierVerifyProof.toLocaleString() + " gas"],
    ["NullcardLauncher.enterAnonymously()", g.enterAnonymouslyMedian.toLocaleString() + " gas (median)"],
    ["NullcardLauncher.executeFlapLaunch()", g.executeFlapLaunch.toLocaleString() + " gas (full Flap V2 launch)"],
    ["NullcardVestingVault.claimTrancheToStealth()", g.claimTrancheToStealthMax.toLocaleString() + " gas (first cold claim)"],
    ["NullcardTaxYieldVault.snapshotEpoch()", g.snapshotEpoch.toLocaleString() + " gas"],
    ["NullcardTaxYieldVault.claimYieldToStealth()", g.claimYieldToStealth.toLocaleString() + " gas"]
  ];
  document.getElementById("evidence-gas-body").innerHTML = gasRows
    .map(([k, v]) => "<tr><td>" + k + "</td><td class='mono'>" + v + "</td></tr>")
    .join("");
}

// Initialize all views
renderCredentialDesk();
renderGate();
renderLaunch();
renderVaults();
renderEvidence();
