// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface IEntryGroth16Verifier {
    function verifyProof(
        uint256[2] calldata _pA,
        uint256[2][2] calldata _pB,
        uint256[2] calldata _pC,
        uint256[5] calldata _pubSignals
    ) external view returns (bool);
}

interface IClaimGroth16Verifier {
    function verifyProof(
        uint256[2] calldata _pA,
        uint256[2][2] calldata _pB,
        uint256[2] calldata _pC,
        uint256[7] calldata _pubSignals
    ) external view returns (bool);
}

interface INullcardLauncherCheck {
    function launching() external view returns (bool);
    function raised() external view returns (uint256);
    function targetRaise() external view returns (uint256);
    function launchId() external view returns (uint256);
    function allocationRoot() external view returns (uint256);
    function claimVerifier() external view returns (address);
    function quoteToken() external view returns (address);
    function creator() external view returns (address);
}
