# Hookbase

**A decentralized contract registry and event indexer for the Stacks blockchain.**

Hookbase is an open, on-chain alternative to subgraph-style indexers. It allows developers to register their Clarity smart contracts, track on-chain hook events, and query indexed data - all anchored to Bitcoin through Stacks.

---

## Why Hookbase?

Existing subgraph solutions (like The Graph) are EVM-centric and require off-chain infrastructure with centralized trust assumptions. Hookbase brings the registry and event accountability layer **on-chain** using Clarity, giving you:

- **Verifiable indexing** - Hook event records are stored on-chain with payload hashes, making tampering detectable
- **Bitcoin finality** - All indexed data is secured by Bitcoin's PoW through Stacks
- **Permissioned nodes** - Only authorized hookbase nodes can write events, preventing spam
- **Predictable contracts** - Clarity's decidability means no reentrancy bugs or hidden surprises

---

## Architecture

```
Off-chain Hookbase Node (Chainhook-based)
        |
        |  watches contract events
        v
  hookbase.clar  <---- Developer registers contract
        |
        |  stores hook event hashes + metadata
        v
   Stacks Chain (anchored to Bitcoin)
```

### Core Components

| Component | Description |
|---|---|
| `hookbase-contract-registry` | Map of registered contracts with owner, ABI hash, and metadata |
| `hookbase-event-index` | Map of indexed hook events keyed by `{contract, hook-id}` |
| `hookbase-authorized-nodes` | Whitelist of nodes permitted to write hook events |
| Admin functions | Pause switch, node management |

---

## Smart Contract

The core contract is written in **Clarity** and lives at `hookbase.clar`.

### Key Functions

#### Registry
```clarity
;; Register your contract for indexing
(hookbase-register-contract contract name description abi-hash)

;; Update metadata
(hookbase-update-contract contract description abi-hash)

;; Deactivate a contract
(hookbase-deactivate-contract contract)
```

#### Event Indexing
```clarity
;; Index a hook event (authorized nodes only)
(hookbase-index-event contract hook-name payload-hash)
```

#### Read-Only Queries
```clarity
;; Look up a contract
(hookbase-get-contract contract)

;; Get a specific hook event
(hookbase-get-event contract hook-id)

;; Global stats
(hookbase-get-total-contracts)
(hookbase-get-total-events)
```

---

## Getting Started

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) - Clarity development toolchain
- [Stacks Wallet](https://wallet.hiro.so/) - for testnet deployment

### Installation

```bash
git clone https://github.com/your-username/hookbase
cd hookbase
clarinet check        # validate contract syntax
clarinet test         # run test suite
```

### Deploy to Testnet

```bash
clarinet deployments apply --testnet
```

### Deploy to Mainnet

```bash
clarinet deployments apply --mainnet
```

---

## Usage Example

**1. Register your contract:**
```clarity
(contract-call? .hookbase hookbase-register-contract
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM.my-defi-contract
  "My DeFi Protocol"
  "Lending and borrowing protocol on Stacks"
  0x...abihash...
)
```

**2. Run a hookbase node** (using Chainhook):
```bash
chainhook predicates apply hookbase-predicate.json --testnet
```

**3. Query indexed hook events:**
```clarity
(contract-call? .hookbase hookbase-get-event
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM.my-defi-contract
  u0
)
```

---

## Roadmap

- [ ] Core registry contract (complete)
- [ ] Chainhook-based hookbase node (off-chain)
- [ ] GraphQL query API layer
- [ ] Web dashboard for browsing indexed contracts
- [ ] Token-gated node staking / slashing
- [ ] Multi-contract batch registration

---

## Contributing

Pull requests are welcome! Please open an issue first to discuss major changes.

---

## License

MIT - Hookbase Contributors