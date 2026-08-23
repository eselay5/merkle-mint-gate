# Deployment checklist

## Before deploy
- [ ] Confirm solc version is 0.8.20 or newer.
- [ ] Generate allowlist leaves from `keccak256(abi.encode(account, max))`.
- [ ] Sort sibling pairs before hashing.
- [ ] Verify the root with a known leaf and proof off-chain.
- [ ] Choose `mintPrice` and `maxSupply`.
- [ ] Choose an admin address that can rotate roots and pause.

## Deploy
- [ ] Run `./scripts/compile.sh`.
- [ ] Deploy `MerkleGatedMint` with `(root, mintPrice, maxSupply, admin)`.
- [ ] Read back `merkleRoot`, `mintPrice`, `maxSupply`, `paused`, and `admin`.
- [ ] Confirm `totalMinted` is zero.

## Smoke test
- [ ] Mint one token with a valid proof and exact payment.
- [ ] Confirm `mintedByLeaf` and `totalMinted` increase.
- [ ] Try the same proof past the cap and confirm `LeafExhausted`.
- [ ] Try a bad proof and confirm `InvalidProof`.
- [ ] Try a batch over `MAX_BATCH` and confirm `ExceedsBatch`.

## Handover
- [ ] Transfer admin to the final owner.
- [ ] Publish the root and allowlist rules.
- [ ] Keep a copy of the tree build script outside this repo.
- [ ] Monitor `LeafMinted` and `RootUpdated` events.
