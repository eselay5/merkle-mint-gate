// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title MerkleGatedMint
/// @notice Allowlist minting with a per-leaf cap enforced by a Merkle root.
/// @dev Leaves are built as keccak256(abi.encode(account, max)). The contract
/// stores only the current root, so root rotation invalidates old proofs.
contract MerkleGatedMint {
    /// @notice Maximum tokens allowed in one mintBatch call.
    uint256 public constant MAX_BATCH = 5;

    /// @notice Address allowed to rotate roots, pause minting, and withdraw.
    address public admin;

    /// @notice Current Merkle root for allowlist leaves.
    bytes32 public merkleRoot;

    /// @notice Price per token in wei.
    uint256 public mintPrice;

    /// @notice Hard cap on total minted tokens.
    uint256 public maxSupply;

    /// @notice Total tokens minted so far.
    uint256 public totalMinted;

    /// @notice Whether minting is paused.
    bool public paused;

    /// @notice Number of tokens minted for each leaf.
    mapping(bytes32 => uint256) public mintedByLeaf;

    /// @notice Number of tokens minted by each address across all leaves.
    mapping(address => uint256) public mintedByAddress;

    /// @notice Emitted when the Merkle root changes.
    event RootUpdated(bytes32 indexed previousRoot, bytes32 indexed newRoot);

    /// @notice Emitted when price, supply, or pause state changes.
    event MintConfigUpdated(uint256 price, uint256 supply, bool paused);

    /// @notice Emitted for every successful mint.
    event LeafMinted(
        bytes32 indexed leaf,
        address indexed minter,
        uint256 quantity,
        uint256 leafTotal
    );

    /// @notice Emitted when the admin withdraws contract balance.
    event Withdraw(address indexed to, uint256 amount);

    /// @notice Emitted when admin control is transferred.
    event AdminChanged(address indexed previousAdmin, address indexed newAdmin);

    /// @notice Caller is not the current admin.
    error NotAdmin(address caller);

    /// @notice Minting is currently paused.
    error Paused();

    /// @notice Merkle proof does not resolve to the stored root.
    error InvalidProof();

    /// @notice Leaf has already consumed its cap.
    error LeafExhausted(bytes32 leaf, uint256 requested, uint256 remaining);

    /// @notice Batch size is outside the allowed range.
    error ExceedsBatch(uint256 requested, uint256 maxBatch);

    /// @notice Quantity must be greater than zero.
    error ZeroQuantity();

    /// @notice Payment does not equal price times quantity.
    error IncorrectPayment(uint256 sent, uint256 required);

    /// @notice Mint would exceed maxSupply.
    error SoldOut(uint256 requested, uint256 remaining);

    /// @notice A required address is zero.
    error ZeroAddress();

    /// @notice Contract has no balance to withdraw.
    error NoBalance();

    /// @notice Native transfer failed.
    error TransferFailed();

    /// @notice New Merkle root is zero.
    error InvalidRoot();

    /// @notice New supply is below already minted tokens.
    error SupplyBelowMinted(uint256 requested, uint256 minted);

    /// @notice Restricts a function to the current admin.
    modifier onlyAdmin() {
        if (msg.sender != admin) {
            revert NotAdmin(msg.sender);
        }
        _;
    }

    /// @notice Deploys the mint gate.
    /// @param root_ Initial Merkle root.
    /// @param price_ Price per token in wei.
    /// @param supply_ Maximum total supply.
    /// @param admin_ Initial admin address.
    constructor(bytes32 root_, uint256 price_, uint256 supply_, address admin_) {
        if (root_ == bytes32(0)) {
            revert InvalidRoot();
        }
        if (admin_ == address(0)) {
            revert ZeroAddress();
        }
        merkleRoot = root_;
        mintPrice = price_;
        maxSupply = supply_;
        admin = admin_;
        emit RootUpdated(bytes32(0), root_);
        emit MintConfigUpdated(price_, supply_, false);
        emit AdminChanged(address(0), admin_);
    }

    /// @notice Mints one token for the caller using an allowlist proof.
    /// @param proof Sorted-pair Merkle proof for the caller and max.
    /// @param max Total number of tokens the leaf may mint.
    function mint(bytes32[] calldata proof, uint256 max) external payable {
        _mint(proof, max, 1);
    }

    /// @notice Mints a small batch for the caller using an allowlist proof.
    /// @param proof Sorted-pair Merkle proof for the caller and max.
    /// @param max Total number of tokens the leaf may mint.
    /// @param quantity Number of tokens to mint in this call.
    function mintBatch(
        bytes32[] calldata proof,
        uint256 max,
        uint256 quantity
    ) external payable {
        if (quantity == 0) {
            revert ZeroQuantity();
        }
        if (quantity > MAX_BATCH) {
            revert ExceedsBatch(quantity, MAX_BATCH);
        }
        _mint(proof, max, quantity);
    }

    /// @notice Returns the canonical leaf for an account and cap.
    /// @param account Address encoded into the leaf.
    /// @param max Total cap encoded into the leaf.
    /// @return leaf Hash used in the Merkle tree.
    function leafFor(address account, uint256 max) public pure returns (bytes32) {
        return keccak256(abi.encode(account, max));
    }

    /// @notice Returns how many tokens an account may still mint for a cap.
    /// @param account Address encoded into the leaf.
    /// @param max Total cap encoded into the leaf.
    /// @return remaining Tokens left for that leaf.
    function remainingFor(address account, uint256 max) external view returns (uint256) {
        bytes32 leaf = leafFor(account, max);
        uint256 used = mintedByLeaf[leaf];
        return used >= max ? 0 : max - used;
    }

    /// @notice Returns the recorded mint count for a raw leaf.
    /// @param leaf Leaf hash to inspect.
    /// @return minted Tokens minted against the leaf.
    function leafStatus(bytes32 leaf) external view returns (uint256) {
        return mintedByLeaf[leaf];
    }

    /// @notice Replaces the Merkle root.
    /// @param newRoot New non-zero root.
    function setMerkleRoot(bytes32 newRoot) external onlyAdmin {
        if (newRoot == bytes32(0)) {
            revert InvalidRoot();
        }
        bytes32 previous = merkleRoot;
        merkleRoot = newRoot;
        emit RootUpdated(previous, newRoot);
    }

    /// @notice Updates price, supply, and pause state.
    /// @param price_ New price per token in wei.
    /// @param supply_ New maximum supply.
    /// @param paused_ New pause state.
    function configure(
        uint256 price_,
        uint256 supply_,
        bool paused_
    ) external onlyAdmin {
        if (supply_ < totalMinted) {
            revert SupplyBelowMinted(supply_, totalMinted);
        }
        mintPrice = price_;
        maxSupply = supply_;
        paused = paused_;
        emit MintConfigUpdated(price_, supply_, paused_);
    }

    /// @notice Pauses or resumes minting.
    /// @param value New pause state.
    function setPaused(bool value) external onlyAdmin {
        paused = value;
        emit MintConfigUpdated(mintPrice, maxSupply, value);
    }

    /// @notice Transfers admin control.
    /// @param newAdmin New non-zero admin address.
    function setAdmin(address newAdmin) external onlyAdmin {
        if (newAdmin == address(0)) {
            revert ZeroAddress();
        }
        address previous = admin;
        admin = newAdmin;
        emit AdminChanged(previous, newAdmin);
    }

    /// @notice Withdraws the full contract balance to a payable address.
    /// @param to Recipient address.
    function withdraw(address payable to) external onlyAdmin {
        if (to == address(0)) {
            revert ZeroAddress();
        }
        uint256 balance = address(this).balance;
        if (balance == 0) {
            revert NoBalance();
        }
        (bool ok, ) = to.call{value: balance}("");
        if (!ok) {
            revert TransferFailed();
        }
        emit Withdraw(to, balance);
    }

    /// @notice Internal mint path shared by mint and mintBatch.
    /// @param proof Sorted-pair Merkle proof.
    /// @param max Cap encoded into the caller leaf.
    /// @param quantity Tokens to mint.
    function _mint(bytes32[] calldata proof, uint256 max, uint256 quantity) internal {
        if (paused) {
            revert Paused();
        }
        if (quantity == 0) {
            revert ZeroQuantity();
        }
        uint256 remainingSupply = maxSupply - totalMinted;
        if (quantity > remainingSupply) {
            revert SoldOut(quantity, remainingSupply);
        }
        bytes32 leaf = leafFor(msg.sender, max);
        if (!_verify(proof, merkleRoot, leaf)) {
            revert InvalidProof();
        }
        uint256 already = mintedByLeaf[leaf];
        if (already + quantity > max) {
            uint256 left = already >= max ? 0 : max - already;
            revert LeafExhausted(leaf, quantity, left);
        }
        uint256 required = mintPrice * quantity;
        if (msg.value != required) {
            revert IncorrectPayment(msg.value, required);
        }
        mintedByLeaf[leaf] = already + quantity;
        mintedByAddress[msg.sender] += quantity;
        totalMinted += quantity;
        emit LeafMinted(leaf, msg.sender, quantity, already + quantity);
    }

    /// @notice Verifies a sorted-pair Merkle proof.
    /// @param proof Sibling hashes from leaf to root.
    /// @param root Root to compare against.
    /// @param leaf Starting leaf hash.
    /// @return valid True when the proof resolves to root.
    function _verify(
        bytes32[] calldata proof,
        bytes32 root,
        bytes32 leaf
    ) internal pure returns (bool) {
        bytes32 computed = leaf;
        for (uint256 i = 0; i < proof.length; i++) {
            bytes32 sibling = proof[i];
            if (computed <= sibling) {
                computed = keccak256(abi.encodePacked(computed, sibling));
            } else {
                computed = keccak256(abi.encodePacked(sibling, computed));
            }
        }
        return computed == root;
    }
}
