#!/usr/bin/env bash
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT_DIR="${ROOT_DIR}/build"
mkdir -p "${OUT_DIR}"
solc --version
solc --bin --abi "${ROOT_DIR}/contracts/MerkleGatedMint.sol" -o "${OUT_DIR}" --overwrite
printf 'artifacts written to %s\n' "${OUT_DIR}"
