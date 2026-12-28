pragma circom 2.1.6;

include "../node_modules/circomlib/circuits/poseidon.circom";
include "../node_modules/circomlib/circuits/mux1.circom";

/// @notice Depth-N Poseidon Merkle inclusion checker.
/// @dev Enforces binary pathIndices (0 = current node on left, 1 = current node on right).
template MerkleInclusion(DEPTH) {
    signal input leaf;
    signal input pathElements[DEPTH];
    signal input pathIndices[DEPTH];
    signal output root;

    signal hashes[DEPTH + 1];
    hashes[0] <== leaf;

    component hashers[DEPTH];
    component mux[DEPTH];

    for (var i = 0; i < DEPTH; i++) {
        // Enforce pathIndices[i] is boolean (0 or 1)
        pathIndices[i] * (1 - pathIndices[i]) === 0;

        mux[i] = MultiMux1(2);
        mux[i].c[0][0] <== hashes[i];
        mux[i].c[0][1] <== pathElements[i];
        mux[i].c[1][0] <== pathElements[i];
        mux[i].c[1][1] <== hashes[i];
        mux[i].s <== pathIndices[i];

        hashers[i] = Poseidon(2);
        hashers[i].inputs[0] <== mux[i].out[0];
        hashers[i].inputs[1] <== mux[i].out[1];
        hashes[i + 1] <== hashers[i].out;
    }

    root <== hashes[DEPTH];
}
