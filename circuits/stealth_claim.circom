pragma circom 2.1.6;

include "./merkle.circom";

/// @title StealthClaim
/// @notice Proves ownership of a recorded allocationCommitment leaf inside the
///         depth-16 vesting/yield Poseidon Merkle tree, derives a unique claimNullifier
///         per (credential, launch, vaultDomain, trancheIndex), and binds the fresh
///         stealthRecipient address so neither a relayer nor a front-runner can hijack payout.
///
/// vaultDomain:
///   0 = Vesting tranche claim (NullcardVestingVault)
///   1 = Tax-yield epoch claim (NullcardTaxYieldVault)
///
/// Public signals order (snarkjs):
///   [0] claimNullifier    = Poseidon(secret, launchId, vaultDomain, trancheIndex)
///   [1] allocationRoot
///   [2] launchId
///   [3] vaultDomain
///   [4] trancheIndex
///   [5] ticketAmount
///   [6] stealthRecipient
template StealthClaim(DEPTH) {
    // Public inputs
    signal input allocationRoot;
    signal input launchId;
    signal input vaultDomain;
    signal input trancheIndex;
    signal input ticketAmount;
    signal input stealthRecipient;

    // Private inputs
    signal input secret;
    signal input pathElements[DEPTH];
    signal input pathIndices[DEPTH];

    // Public output
    signal output claimNullifier;

    // 1. Reconstruct allocation leaf = Poseidon(secret, launchId, ticketAmount)
    component leafHasher = Poseidon(3);
    leafHasher.inputs[0] <== secret;
    leafHasher.inputs[1] <== launchId;
    leafHasher.inputs[2] <== ticketAmount;

    // 2. Verify Merkle inclusion in allocationRoot
    component merkle = MerkleInclusion(DEPTH);
    merkle.leaf <== leafHasher.out;
    for (var i = 0; i < DEPTH; i++) {
        merkle.pathElements[i] <== pathElements[i];
        merkle.pathIndices[i] <== pathIndices[i];
    }
    merkle.root === allocationRoot;

    // 3. Domain-separated claim nullifier (prevents replay across tranches & vaults)
    component nullifierHasher = Poseidon(4);
    nullifierHasher.inputs[0] <== secret;
    nullifierHasher.inputs[1] <== launchId;
    nullifierHasher.inputs[2] <== vaultDomain;
    nullifierHasher.inputs[3] <== trancheIndex;
    claimNullifier <== nullifierHasher.out;

    // 4. Quadratic binding of stealthRecipient into R1CS so it cannot be tampered with
    signal stealthBound;
    stealthBound <== stealthRecipient * stealthRecipient;
}

component main {public [allocationRoot, launchId, vaultDomain, trancheIndex, ticketAmount, stealthRecipient]} = StealthClaim(16);
