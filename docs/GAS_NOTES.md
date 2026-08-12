# Gas and storage notes

## Storage layout
- `admin` (20 bytes) packs with `paused` (1 byte) in slot 0.
- `merkleRoot`, `mintPrice`, `maxSupply`, `totalMinted` each take a full slot.
- `mintedByLeaf` is a mapping keyed by the leaf hash.
- `mintedByAddress` is a convenience counter for views and events.

## Hot paths
- `mint` reads root, price, supply, leaf usage, then writes leaf usage, address usage, and total supply.
- Proof verification costs one keccak256 per proof element plus sorting branch.
- Sorted-pair hashing avoids needing an index or proof direction array.

## Bounds
- `MAX_BATCH = 5` limits loop and write pressure per transaction.
- `mintBatch` is optional; `mint` always writes quantity 1.
- Supply and leaf checks run before the payment check.
- Reverts use custom errors to avoid long string storage.

## Operational advice
- Keep allowlist trees shallow; 10-14 proof elements is common for thousands of leaves.
- Rotate the root only after announcing the change.
- Use `remainingFor` to preflight a wallet before submitting a mint.
