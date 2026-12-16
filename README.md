# merkle-mint-gate

Merkle-gated minting contract for allowlist drops. A leaf commits to an address and a per-address mint cap, so one proof cannot be replayed beyond its allowance.

## What it does
- Verifies a sorted-pair Merkle proof against an admin-controlled root.
- Derives the leaf as `keccak256(abi.encode(msg.sender, max))`.
- Mints one token per `mint(proof, max)` call.
- Adds `mintBatch(proof, max, quantity)` for up to five tokens at once.
- Tracks usage per leaf in `mintedByLeaf`.
- Emits `LeafMinted` with the leaf, minter, quantity, and new leaf total.

## Edge cases
- A zero root is rejected when setting the root.
- Paused mints revert before proof verification.
- `max` is the total cap for that leaf, not the current call size.
- Batch calls larger than `MAX_BATCH` revert.
- Payment must equal `mintPrice * quantity`.
- Admin can pause, update price/supply, rotate the root, withdraw, or transfer admin.

## Usage
```bash
./scripts/compile.sh
```

Deployment outline:
1. Build the allowlist off-chain: leaf = `keccak256(abi.encode(account, max))`.
2. Sort each pair before hashing in the tree.
3. Deploy with `root`, `mintPrice`, `maxSupply`, and `admin`.
4. Call `mint(proof, max)` with exact payment.

## Events
- `LeafMinted` records leaf, minter, quantity, and new leaf total.
- `RootUpdated` records the old and new root.

## Caveats
- The contract stores only the current root; old roots stop working immediately.
- Changing `max` changes the leaf and therefore the proof.
- Supply changes cannot drop below `totalMinted`.
- This repo has no Foundry or Hardhat setup; it targets plain `solc`.

## Check
`./scripts/compile.sh` runs `solc --bin --abi` for the contract.
