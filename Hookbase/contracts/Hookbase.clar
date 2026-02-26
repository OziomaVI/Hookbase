;; ============================================================
;; Hookbase - On-chain Contract Registry & Event Index
;; A decentralized indexer registry on the Stacks blockchain
;; ============================================================

;; -------------------------------------------------------
;; Constants
;; -------------------------------------------------------
(define-constant HOOKBASE-OWNER tx-sender)
(define-constant ERR-NOT-OWNER (err u100))
(define-constant ERR-ALREADY-REGISTERED (err u101))
(define-constant ERR-NOT-FOUND (err u102))
(define-constant ERR-INVALID-INPUT (err u103))
(define-constant ERR-NOT-AUTHORIZED (err u104))
(define-constant ERR-PAUSED (err u105))

;; -------------------------------------------------------
;; Data Variables
;; -------------------------------------------------------

;; Tracks total number of registered contracts
(define-data-var hookbase-total-contracts uint u0)

;; Tracks total number of indexed events
(define-data-var hookbase-total-events uint u0)

;; Pause switch for emergency stop
(define-data-var hookbase-is-paused bool false)

;; -------------------------------------------------------
;; Data Maps
;; -------------------------------------------------------

;; Registry of indexed contracts
;; key: contract principal
;; value: metadata about the contract
(define-map hookbase-contract-registry
  principal
  {
    owner: principal,
    name: (string-ascii 64),
    description: (string-ascii 256),
    abi-hash: (buff 32),        ;; SHA256 hash of the contract ABI
    registered-at: uint,        ;; block height
    active: bool,
    hook-count: uint
  }
)

;; Index of events emitted by registered contracts
;; key: { contract, hook-id }
(define-map hookbase-event-index
  { contract: principal, hook-id: uint }
  {
    hook-name: (string-ascii 64),
    block-height: uint,
    tx-sender: principal,
    payload-hash: (buff 32)     ;; hash of the serialized event payload
  }
)

;; Tracks the next hook ID per contract
(define-map hookbase-hook-nonce principal uint)

;; Authorized hookbase nodes that can write events
(define-map hookbase-authorized-nodes principal bool)

;; -------------------------------------------------------
;; Private Helpers
;; -------------------------------------------------------

(define-private (is-hookbase-owner)
  (is-eq tx-sender HOOKBASE-OWNER)
)

(define-private (is-hookbase-node)
  (default-to false (map-get? hookbase-authorized-nodes tx-sender))
)

(define-private (get-next-hook-id (contract principal))
  (let ((current (default-to u0 (map-get? hookbase-hook-nonce contract))))
    (begin
      (map-set hookbase-hook-nonce contract (+ current u1))
      current
    )
  )
)

;; -------------------------------------------------------
;; Admin Functions
;; -------------------------------------------------------

;; Pause / unpause the contract
(define-public (hookbase-set-paused (paused bool))
  (begin
    (asserts! (is-hookbase-owner) ERR-NOT-OWNER)
    (var-set hookbase-is-paused paused)
    (ok paused)
  )
)

;; Add an authorized hookbase node
(define-public (hookbase-authorize-node (node principal))
  (begin
    (asserts! (is-hookbase-owner) ERR-NOT-OWNER)
    (map-set hookbase-authorized-nodes node true)
    (ok true)
  )
)

;; Remove an authorized hookbase node
(define-public (hookbase-revoke-node (node principal))
  (begin
    (asserts! (is-hookbase-owner) ERR-NOT-OWNER)
    (map-delete hookbase-authorized-nodes node)
    (ok true)
  )
)

;; -------------------------------------------------------
;; Contract Registry Functions
;; -------------------------------------------------------

;; Register a contract for indexing
(define-public (hookbase-register-contract
    (contract principal)
    (name (string-ascii 64))
    (description (string-ascii 256))
    (abi-hash (buff 32))
  )
  (begin
    (asserts! (not (var-get hookbase-is-paused)) ERR-PAUSED)
    (asserts! (is-none (map-get? hookbase-contract-registry contract)) ERR-ALREADY-REGISTERED)
    (asserts! (> (len name) u0) ERR-INVALID-INPUT)

    (map-set hookbase-contract-registry contract {
      owner: tx-sender,
      name: name,
      description: description,
      abi-hash: abi-hash,
      registered-at: stacks-block-height,
      active: true,
      hook-count: u0
    })

    (var-set hookbase-total-contracts (+ (var-get hookbase-total-contracts) u1))
    (print { event: "hookbase-contract-registered", contract: contract, owner: tx-sender, block: stacks-block-height })
    (ok true)
  )
)

;; Update contract metadata (owner only)
(define-public (hookbase-update-contract
    (contract principal)
    (description (string-ascii 256))
    (abi-hash (buff 32))
  )
  (let ((entry (unwrap! (map-get? hookbase-contract-registry contract) ERR-NOT-FOUND)))
    (begin
      (asserts! (not (var-get hookbase-is-paused)) ERR-PAUSED)
      (asserts! (is-eq tx-sender (get owner entry)) ERR-NOT-AUTHORIZED)

      (map-set hookbase-contract-registry contract (merge entry {
        description: description,
        abi-hash: abi-hash
      }))

      (print { event: "hookbase-contract-updated", contract: contract, block: stacks-block-height })
      (ok true)
    )
  )
)

;; Deactivate a contract from indexing
(define-public (hookbase-deactivate-contract (contract principal))
  (let ((entry (unwrap! (map-get? hookbase-contract-registry contract) ERR-NOT-FOUND)))
    (begin
      (asserts! (or (is-hookbase-owner) (is-eq tx-sender (get owner entry))) ERR-NOT-AUTHORIZED)
      (map-set hookbase-contract-registry contract (merge entry { active: false }))
      (print { event: "hookbase-contract-deactivated", contract: contract, block: stacks-block-height })
      (ok true)
    )
  )
)

;; -------------------------------------------------------
;; Event Indexing Functions
;; -------------------------------------------------------

;; Index a new hook event for a registered contract
;; Called by authorized hookbase nodes off-chain
(define-public (hookbase-index-event
    (contract principal)
    (hook-name (string-ascii 64))
    (payload-hash (buff 32))
  )
  (let (
    (entry (unwrap! (map-get? hookbase-contract-registry contract) ERR-NOT-FOUND))
    (hook-id (get-next-hook-id contract))
  )
    (begin
      (asserts! (not (var-get hookbase-is-paused)) ERR-PAUSED)
      (asserts! (is-hookbase-node) ERR-NOT-AUTHORIZED)
      (asserts! (get active entry) ERR-NOT-FOUND)
      (asserts! (> (len hook-name) u0) ERR-INVALID-INPUT)

      (map-set hookbase-event-index
        { contract: contract, hook-id: hook-id }
        {
          hook-name: hook-name,
          block-height: stacks-block-height,
          tx-sender: tx-sender,
          payload-hash: payload-hash
        }
      )

      ;; Update hook count on registry entry
      (map-set hookbase-contract-registry contract (merge entry {
        hook-count: (+ (get hook-count entry) u1)
      }))

      (var-set hookbase-total-events (+ (var-get hookbase-total-events) u1))
      (print {
        event: "hookbase-event-indexed",
        contract: contract,
        hook-id: hook-id,
        hook-name: hook-name,
        block: stacks-block-height
      })
      (ok hook-id)
    )
  )
)

;; -------------------------------------------------------
;; Read-Only Functions
;; -------------------------------------------------------

;; Get contract registry entry
(define-read-only (hookbase-get-contract (contract principal))
  (map-get? hookbase-contract-registry contract)
)

;; Get a specific indexed hook event
(define-read-only (hookbase-get-event (contract principal) (hook-id uint))
  (map-get? hookbase-event-index { contract: contract, hook-id: hook-id })
)

;; Get total registered contracts
(define-read-only (hookbase-get-total-contracts)
  (var-get hookbase-total-contracts)
)

;; Get total indexed events
(define-read-only (hookbase-get-total-events)
  (var-get hookbase-total-events)
)

;; Get the current hook nonce for a contract
(define-read-only (hookbase-get-hook-nonce (contract principal))
  (default-to u0 (map-get? hookbase-hook-nonce contract))
)

;; Check if an address is an authorized hookbase node
(define-read-only (hookbase-is-authorized-node (node principal))
  (default-to false (map-get? hookbase-authorized-nodes node))
)

;; Check if hookbase is paused
(define-read-only (hookbase-get-paused)
  (var-get hookbase-is-paused)
)
