pragma circom 2.1.6;

include "./merkle.circom";

/// @title CredentialEntry
/// @notice Proves anonymous membership in a depth-16 Poseidon Merkle tree of approved
///         community credentials, derives a deterministic per-launch entryNullifier
///         (1 credential = 1 entry per launch), and commits to the private allocation leaf.
///
/// Public signals order (snarkjs):
///   [0] entryNullifier        = Poseidon(secret, launchId)
///   [1] allocationCommitment  = Poseidon(secret, launchId, ticketAmount)
///   [2] credentialRoot
///   [3] launchId
///   [4] ticketAmount
template CredentialEntry(DEPTH) {
    // Public inputs
    signal input credentialRoot;
    signal input launchId;
    signal input ticketAmount;

    // Private inputs
    signal input secret;
    signal input pathElements[DEPTH];
    signal input pathIndices[DEPTH];

    // Public outputs
    signal output entryNullifier;
    signal output allocationCommitment;

    // 1. Credential leaf = Poseidon(secret)
    component leafHasher = Poseidon(1);
    leafHasher.inputs[0] <== secret;

    // 2. Verify Merkle inclusion in credentialRoot
    component merkle = MerkleInclusion(DEPTH);
    merkle.leaf <== leafHasher.out;
    for (var i = 0; i < DEPTH; i++) {
        merkle.pathElements[i] <== pathElements[i];
        merkle.pathIndices[i] <== pathIndices[i];
    }
    merkle.root === credentialRoot;

    // 3. Deterministic anti-sybil nullifier per (credential, launch)
    component nullifierHasher = Poseidon(2);
    nullifierHasher.inputs[0] <== secret;
    nullifierHasher.inputs[1] <== launchId;
    entryNullifier <== nullifierHasher.out;

    // 4. Allocation leaf commitment for the downstream vesting & tax-yield tree
    component allocHasher = Poseidon(3);
    allocHasher.inputs[0] <== secret;
    allocHasher.inputs[1] <== launchId;
    allocHasher.inputs[2] <== ticketAmount;
    allocationCommitment <== allocHasher.out;
}

component main {public [credentialRoot, launchId, ticketAmount]} = CredentialEntry(16);
