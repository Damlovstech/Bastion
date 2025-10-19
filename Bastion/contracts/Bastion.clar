;; Bastion - Digital Twin Management for IoT Devices
;; A decentralized protocol for managing IoT digital twins with verifiable data integrity,
;; monetization capabilities, and cross-device synchronization on Stacks blockchain

;; ========================================
;; Constants and Error Codes
;; ========================================

(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_NOT_FOUND (err u101))
(define-constant ERR_ALREADY_EXISTS (err u102))
(define-constant ERR_INVALID_PARAMS (err u103))
(define-constant ERR_DEVICE_INACTIVE (err u104))
(define-constant ERR_TWIN_LOCKED (err u105))
(define-constant ERR_INSUFFICIENT_BALANCE (err u106))
(define-constant ERR_STALE_DATA (err u107))
(define-constant ERR_INVALID_SIGNATURE (err u108))
(define-constant ERR_ORACLE_NOT_AUTHORIZED (err u109))
(define-constant ERR_INVALID_STAKE (err u110))
(define-constant ERR_COOLDOWN_ACTIVE (err u111))
(define-constant ERR_THRESHOLD_NOT_MET (err u112))

;; Protocol parameters
(define-constant MIN_STAKE_AMOUNT u1000000) ;; 1 STX in microSTX
(define-constant DATA_FRESHNESS_WINDOW u144) ;; ~24 hours in blocks
(define-constant ORACLE_COOLDOWN u6) ;; blocks between updates
(define-constant CONSENSUS_THRESHOLD u66) ;; 66% agreement required

;; ========================================
;; Data Variables
;; ========================================

(define-data-var protocol-enabled bool true)
(define-data-var total-devices uint u0)
(define-data-var total-twins uint u0)
(define-data-var protocol-fee-rate uint u250) ;; 2.5% in basis points
(define-data-var treasury principal CONTRACT_OWNER)

;; ========================================
;; Data Maps
;; ========================================

;; Core device registry
(define-map devices
    { device-id: (string-ascii 64) }
    {
        owner: principal,
        device-type: (string-ascii 32),
        manufacturer: (string-ascii 64),
        created-at: uint,
        is-active: bool,
        stake-amount: uint,
        reputation-score: uint,
        total-updates: uint
    }
)

;; Digital twin state storage
(define-map digital-twins
    { twin-id: (string-ascii 64) }
    {
        device-id: (string-ascii 64),
        state-hash: (buff 32),
        metadata-uri: (string-utf8 256),
        last-sync: uint,
        sync-count: uint,
        is-locked: bool,
        access-control: (list 10 principal)
    }
)

;; Time-series data storage with merkle root for efficient verification
(define-map twin-data-snapshots
    { twin-id: (string-ascii 64), block-height: uint }
    {
        data-hash: (buff 32),
        merkle-root: (buff 32),
        validator: principal,
        validation-timestamp: uint,
        consensus-weight: uint
    }
)

;; Oracle authorization and reputation
(define-map authorized-oracles
    principal
    {
        is-authorized: bool,
        reputation: uint,
        total-validations: uint,
        successful-validations: uint,
        last-validation: uint,
        stake: uint
    }
)

;; Data marketplace - monetize twin data access
(define-map data-access-subscriptions
    { subscriber: principal, twin-id: (string-ascii 64) }
    {
        subscription-tier: uint,
        expires-at: uint,
        total-paid: uint,
        access-count: uint
    }
)

;; Cross-device synchronization groups
(define-map sync-groups
    { group-id: (string-ascii 64) }
    {
        admin: principal,
        twin-ids: (list 50 (string-ascii 64)),
        sync-policy: uint, ;; 0=manual, 1=automatic, 2=consensus-based
        last-sync: uint
    }
)

;; Analytics and metrics aggregation
(define-map twin-analytics
    { twin-id: (string-ascii 64) }
    {
        data-points-count: uint,
        total-revenue: uint,
        subscriber-count: uint,
        uptime-percentage: uint,
        last-calculated: uint
    }
)

;; Governance proposals for protocol upgrades
(define-map governance-proposals
    uint
    {
        proposer: principal,
        description: (string-utf8 256),
        votes-for: uint,
        votes-against: uint,
        executed: bool,
        created-at: uint,
        expires-at: uint
    }
)

(define-data-var proposal-nonce uint u0)

;; ========================================
;; Private Helper Functions
;; ========================================

(define-private (is-device-owner (device-id (string-ascii 64)) (caller principal))
    (match (map-get? devices { device-id: device-id })
        device (is-eq (get owner device) caller)
        false
    )
)

(define-private (is-twin-accessible (twin-id (string-ascii 64)) (caller principal))
    (match (map-get? digital-twins { twin-id: twin-id })
        twin (or
            (is-device-owner (get device-id twin) caller)
            (is-some (index-of (get access-control twin) caller))
        )
        false
    )
)

(define-private (calculate-reputation-delta (success bool))
    (if success u10 u5)
)

(define-private (validate-data-freshness (last-sync uint))
    (<= (- stacks-block-height last-sync) DATA_FRESHNESS_WINDOW)
)

(define-private (calculate-protocol-fee (amount uint))
    (/ (* amount (var-get protocol-fee-rate)) u10000)
)

;; ========================================
;; Device Management Functions
;; ========================================

(define-public (register-device 
    (device-id (string-ascii 64))
    (device-type (string-ascii 32))
    (manufacturer (string-ascii 64))
    (stake-amount uint))
    (let
        (
            (existing-device (map-get? devices { device-id: device-id }))
        )
        (asserts! (var-get protocol-enabled) ERR_UNAUTHORIZED)
        (asserts! (is-none existing-device) ERR_ALREADY_EXISTS)
        (asserts! (>= stake-amount MIN_STAKE_AMOUNT) ERR_INVALID_STAKE)
        
        ;; Transfer stake to contract
        (try! (stx-transfer? stake-amount tx-sender (as-contract tx-sender)))
        
        ;; Register device
        (map-set devices
            { device-id: device-id }
            {
                owner: tx-sender,
                device-type: device-type,
                manufacturer: manufacturer,
                created-at: stacks-block-height,
                is-active: true,
                stake-amount: stake-amount,
                reputation-score: u100,
                total-updates: u0
            }
        )
        
        (var-set total-devices (+ (var-get total-devices) u1))
        (ok true)
    )
)

(define-public (deactivate-device (device-id (string-ascii 64)))
    (let
        (
            (device (unwrap! (map-get? devices { device-id: device-id }) ERR_NOT_FOUND))
        )
        (asserts! (is-eq (get owner device) tx-sender) ERR_UNAUTHORIZED)
        (asserts! (get is-active device) ERR_DEVICE_INACTIVE)
        
        ;; Return stake
        (try! (as-contract (stx-transfer? (get stake-amount device) tx-sender (get owner device))))
        
        ;; Update device status
        (map-set devices
            { device-id: device-id }
            (merge device { is-active: false })
        )
        
        (ok true)
    )
)

(define-public (update-device-reputation 
    (device-id (string-ascii 64))
    (delta int))
    (let
        (
            (device (unwrap! (map-get? devices { device-id: device-id }) ERR_NOT_FOUND))
            (oracle (unwrap! (map-get? authorized-oracles tx-sender) ERR_ORACLE_NOT_AUTHORIZED))
            (new-reputation (if (> delta 0)
                (+ (get reputation-score device) (to-uint delta))
                (if (> (get reputation-score device) (to-uint (* delta -1)))
                    (- (get reputation-score device) (to-uint (* delta -1)))
                    u0
                )
            ))
        )
        (asserts! (get is-authorized oracle) ERR_ORACLE_NOT_AUTHORIZED)
        
        (map-set devices
            { device-id: device-id }
            (merge device { reputation-score: new-reputation })
        )
        
        (ok new-reputation)
    )
)

;; ========================================
;; Digital Twin Management
;; ========================================

(define-public (create-digital-twin
    (twin-id (string-ascii 64))
    (device-id (string-ascii 64))
    (initial-state-hash (buff 32))
    (metadata-uri (string-utf8 256)))
    (let
        (
            (device (unwrap! (map-get? devices { device-id: device-id }) ERR_NOT_FOUND))
            (existing-twin (map-get? digital-twins { twin-id: twin-id }))
        )
        (asserts! (is-device-owner device-id tx-sender) ERR_UNAUTHORIZED)
        (asserts! (get is-active device) ERR_DEVICE_INACTIVE)
        (asserts! (is-none existing-twin) ERR_ALREADY_EXISTS)
        
        (map-set digital-twins
            { twin-id: twin-id }
            {
                device-id: device-id,
                state-hash: initial-state-hash,
                metadata-uri: metadata-uri,
                last-sync: stacks-block-height,
                sync-count: u0,
                is-locked: false,
                access-control: (list tx-sender)
            }
        )
        
        (var-set total-twins (+ (var-get total-twins) u1))
        
        ;; Initialize analytics
        (map-set twin-analytics
            { twin-id: twin-id }
            {
                data-points-count: u0,
                total-revenue: u0,
                subscriber-count: u0,
                uptime-percentage: u100,
                last-calculated: stacks-block-height
            }
        )
        
        (ok true)
    )
)

(define-public (sync-twin-state
    (twin-id (string-ascii 64))
    (new-state-hash (buff 32))
    (data-hash (buff 32))
    (merkle-root (buff 32)))
    (let
        (
            (twin (unwrap! (map-get? digital-twins { twin-id: twin-id }) ERR_NOT_FOUND))
            (device (unwrap! (map-get? devices { device-id: (get device-id twin) }) ERR_NOT_FOUND))
            (analytics (unwrap! (map-get? twin-analytics { twin-id: twin-id }) ERR_NOT_FOUND))
        )
        (asserts! (is-twin-accessible twin-id tx-sender) ERR_UNAUTHORIZED)
        (asserts! (not (get is-locked twin)) ERR_TWIN_LOCKED)
        (asserts! (get is-active device) ERR_DEVICE_INACTIVE)
        
        ;; Update twin state
        (map-set digital-twins
            { twin-id: twin-id }
            (merge twin {
                state-hash: new-state-hash,
                last-sync: stacks-block-height,
                sync-count: (+ (get sync-count twin) u1)
            })
        )
        
        ;; Store snapshot
        (map-set twin-data-snapshots
            { twin-id: twin-id, block-height: stacks-block-height }
            {
                data-hash: data-hash,
                merkle-root: merkle-root,
                validator: tx-sender,
                validation-timestamp: stacks-block-height,
                consensus-weight: u100
            }
        )
        
        ;; Update device metrics
        (map-set devices
            { device-id: (get device-id twin) }
            (merge device { total-updates: (+ (get total-updates device) u1) })
        )
        
        ;; Update analytics
        (map-set twin-analytics
            { twin-id: twin-id }
            (merge analytics { 
                data-points-count: (+ (get data-points-count analytics) u1),
                last-calculated: stacks-block-height
            })
        )
        
        (ok true)
    )
)

(define-public (grant-twin-access
    (twin-id (string-ascii 64))
    (grantee principal))
    (let
        (
            (twin (unwrap! (map-get? digital-twins { twin-id: twin-id }) ERR_NOT_FOUND))
            (device (unwrap! (map-get? devices { device-id: (get device-id twin) }) ERR_NOT_FOUND))
            (current-acl (get access-control twin))
        )
        (asserts! (is-eq (get owner device) tx-sender) ERR_UNAUTHORIZED)
        (asserts! (is-none (index-of current-acl grantee)) ERR_ALREADY_EXISTS)
        (asserts! (< (len current-acl) u10) ERR_INVALID_PARAMS)
        
        (map-set digital-twins
            { twin-id: twin-id }
            (merge twin { access-control: (unwrap-panic (as-max-len? (append current-acl grantee) u10)) })
        )
        
        (ok true)
    )
)

(define-public (revoke-twin-access
    (twin-id (string-ascii 64))
    (revokee principal))
    (let
        (
            (twin (unwrap! (map-get? digital-twins { twin-id: twin-id }) ERR_NOT_FOUND))
            (device (unwrap! (map-get? devices { device-id: (get device-id twin) }) ERR_NOT_FOUND))
            (current-acl (get access-control twin))
            (revokee-index (unwrap! (index-of current-acl revokee) ERR_NOT_FOUND))
        )
        (asserts! (is-eq (get owner device) tx-sender) ERR_UNAUTHORIZED)
        
        (map-set digital-twins
            { twin-id: twin-id }
            (merge twin { 
                access-control: (unwrap-panic (as-max-len? 
                    (concat 
                        (unwrap-panic (slice? current-acl u0 revokee-index))
                        (unwrap-panic (slice? current-acl (+ revokee-index u1) (len current-acl)))
                    ) 
                    u10))
            })
        )
        
        (ok true)
    )
)

(define-public (lock-twin (twin-id (string-ascii 64)))
    (let
        (
            (twin (unwrap! (map-get? digital-twins { twin-id: twin-id }) ERR_NOT_FOUND))
        )
        (asserts! (is-device-owner (get device-id twin) tx-sender) ERR_UNAUTHORIZED)
        
        (map-set digital-twins
            { twin-id: twin-id }
            (merge twin { is-locked: true })
        )
        
        (ok true)
    )
)

(define-public (unlock-twin (twin-id (string-ascii 64)))
    (let
        (
            (twin (unwrap! (map-get? digital-twins { twin-id: twin-id }) ERR_NOT_FOUND))
        )
        (asserts! (is-device-owner (get device-id twin) tx-sender) ERR_UNAUTHORIZED)
        
        (map-set digital-twins
            { twin-id: twin-id }
            (merge twin { is-locked: false })
        )
        
        (ok true)
    )
)

;; ========================================
;; Oracle and Validation System
;; ========================================

(define-public (register-oracle (stake uint))
    (let
        (
            (existing-oracle (map-get? authorized-oracles tx-sender))
        )
        (asserts! (is-none existing-oracle) ERR_ALREADY_EXISTS)
        (asserts! (>= stake MIN_STAKE_AMOUNT) ERR_INVALID_STAKE)
        
        ;; Transfer stake
        (try! (stx-transfer? stake tx-sender (as-contract tx-sender)))
        
        (map-set authorized-oracles
            tx-sender
            {
                is-authorized: true,
                reputation: u100,
                total-validations: u0,
                successful-validations: u0,
                last-validation: u0,
                stake: stake
            }
        )
        
        (ok true)
    )
)

(define-public (validate-twin-data
    (twin-id (string-ascii 64))
    (block-height-to-validate uint)
    (is-valid bool))
    (let
        (
            (oracle (unwrap! (map-get? authorized-oracles tx-sender) ERR_ORACLE_NOT_AUTHORIZED))
            (snapshot (unwrap! (map-get? twin-data-snapshots 
                { twin-id: twin-id, block-height: block-height-to-validate }) 
                ERR_NOT_FOUND))
        )
        (asserts! (get is-authorized oracle) ERR_ORACLE_NOT_AUTHORIZED)
        (asserts! (>= (- stacks-block-height (get last-validation oracle)) ORACLE_COOLDOWN) ERR_COOLDOWN_ACTIVE)
        
        ;; Update oracle stats
        (map-set authorized-oracles
            tx-sender
            (merge oracle {
                total-validations: (+ (get total-validations oracle) u1),
                successful-validations: (if is-valid 
                    (+ (get successful-validations oracle) u1)
                    (get successful-validations oracle)),
                last-validation: stacks-block-height,
                reputation: (if is-valid
                    (+ (get reputation oracle) u5)
                    (if (> (get reputation oracle) u3)
                        (- (get reputation oracle) u3)
                        u0))
            })
        )
        
        ;; Update snapshot consensus weight
        (map-set twin-data-snapshots
            { twin-id: twin-id, block-height: block-height-to-validate }
            (merge snapshot {
                consensus-weight: (if is-valid
                    (+ (get consensus-weight snapshot) u10)
                    (get consensus-weight snapshot))
            })
        )
        
        (ok true)
    )
)

(define-public (slash-oracle (oracle-principal principal))
    (let
        (
            (oracle (unwrap! (map-get? authorized-oracles oracle-principal) ERR_NOT_FOUND))
            (slash-amount (/ (get stake oracle) u10))
        )
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (asserts! (get is-authorized oracle) ERR_ORACLE_NOT_AUTHORIZED)
        
        ;; Transfer slashed amount to treasury
        (try! (as-contract (stx-transfer? slash-amount tx-sender (var-get treasury))))
        
        ;; Update oracle
        (map-set authorized-oracles
            oracle-principal
            (merge oracle {
                stake: (- (get stake oracle) slash-amount),
                reputation: (if (> (get reputation oracle) u20)
                    (- (get reputation oracle) u20)
                    u0)
            })
        )
        
        (ok true)
    )
)

;; ========================================
;; Data Marketplace Functions
;; ========================================

(define-public (subscribe-to-twin-data
    (twin-id (string-ascii 64))
    (tier uint)
    (payment uint))
    (let
        (
            (twin (unwrap! (map-get? digital-twins { twin-id: twin-id }) ERR_NOT_FOUND))
            (device (unwrap! (map-get? devices { device-id: (get device-id twin) }) ERR_NOT_FOUND))
            (analytics (unwrap! (map-get? twin-analytics { twin-id: twin-id }) ERR_NOT_FOUND))
            (fee (calculate-protocol-fee payment))
            (owner-payment (- payment fee))
            (duration (if (is-eq tier u1) u144 ;; Basic: ~1 day
                       (if (is-eq tier u2) u1008 ;; Premium: ~1 week
                       u4320))) ;; Enterprise: ~1 month
        )
        (asserts! (get is-active device) ERR_DEVICE_INACTIVE)
        (asserts! (<= tier u3) ERR_INVALID_PARAMS)
        
        ;; Transfer payment
        (try! (stx-transfer? fee tx-sender (var-get treasury)))
        (try! (stx-transfer? owner-payment tx-sender (get owner device)))
        
        ;; Create/update subscription
        (map-set data-access-subscriptions
            { subscriber: tx-sender, twin-id: twin-id }
            {
                subscription-tier: tier,
                expires-at: (+ stacks-block-height duration),
                total-paid: payment,
                access-count: u0
            }
        )
        
        ;; Update analytics
        (map-set twin-analytics
            { twin-id: twin-id }
            (merge analytics {
                total-revenue: (+ (get total-revenue analytics) payment),
                subscriber-count: (+ (get subscriber-count analytics) u1)
            })
        )
        
        (ok true)
    )
)

(define-public (access-twin-data (twin-id (string-ascii 64)))
    (let
        (
            (subscription (unwrap! (map-get? data-access-subscriptions 
                { subscriber: tx-sender, twin-id: twin-id }) 
                ERR_NOT_FOUND))
        )
        (asserts! (> (get expires-at subscription) stacks-block-height) ERR_UNAUTHORIZED)
        
        ;; Increment access count
        (map-set data-access-subscriptions
            { subscriber: tx-sender, twin-id: twin-id }
            (merge subscription { access-count: (+ (get access-count subscription) u1) })
        )
        
        (ok true)
    )
)

;; ========================================
;; Synchronization Groups
;; ========================================

(define-public (create-sync-group
    (group-id (string-ascii 64))
    (twin-ids (list 50 (string-ascii 64)))
    (sync-policy uint))
    (let
        (
            (existing-group (map-get? sync-groups { group-id: group-id }))
        )
        (asserts! (is-none existing-group) ERR_ALREADY_EXISTS)
        (asserts! (<= sync-policy u2) ERR_INVALID_PARAMS)
        (asserts! (> (len twin-ids) u0) ERR_INVALID_PARAMS)
        
        ;; Verify ownership of all twins
        (asserts! (fold check-twin-ownership twin-ids true) ERR_UNAUTHORIZED)
        
        (map-set sync-groups
            { group-id: group-id }
            {
                admin: tx-sender,
                twin-ids: twin-ids,
                sync-policy: sync-policy,
                last-sync: stacks-block-height
            }
        )
        
        (ok true)
    )
)

(define-private (check-twin-ownership (twin-id (string-ascii 64)) (acc bool))
    (and acc (is-twin-accessible twin-id tx-sender))
)

(define-public (trigger-group-sync (group-id (string-ascii 64)))
    (let
        (
            (group (unwrap! (map-get? sync-groups { group-id: group-id }) ERR_NOT_FOUND))
        )
        (asserts! (is-eq (get admin group) tx-sender) ERR_UNAUTHORIZED)
        
        (map-set sync-groups
            { group-id: group-id }
            (merge group { last-sync: stacks-block-height })
        )
        
        (ok true)
    )
)

;; ========================================
;; Governance Functions
;; ========================================

(define-public (create-proposal (description (string-utf8 256)))
    (let
        (
            (proposal-id (var-get proposal-nonce))
        )
        (map-set governance-proposals
            proposal-id
            {
                proposer: tx-sender,
                description: description,
                votes-for: u0,
                votes-against: u0,
                executed: false,
                created-at: stacks-block-height,
                expires-at: (+ stacks-block-height u1008) ;; ~1 week
            }
        )
        
        (var-set proposal-nonce (+ proposal-id u1))
        (ok proposal-id)
    )
)

(define-public (vote-on-proposal (proposal-id uint) (vote-for bool))
    (let
        (
            (proposal (unwrap! (map-get? governance-proposals proposal-id) ERR_NOT_FOUND))
            (device-count (var-get total-devices))
        )
        (asserts! (< stacks-block-height (get expires-at proposal)) ERR_INVALID_PARAMS)
        (asserts! (not (get executed proposal)) ERR_INVALID_PARAMS)
        
        ;; Simple voting: 1 device = 1 vote (could be enhanced with stake-weighted voting)
        (map-set governance-proposals
            proposal-id
            (merge proposal {
                votes-for: (if vote-for (+ (get votes-for proposal) u1) (get votes-for proposal)),
                votes-against: (if vote-for (get votes-against proposal) (+ (get votes-against proposal) u1))
            })
        )
        
        (ok true)
    )
)

;; ========================================
;; Admin Functions
;; ========================================

(define-public (update-protocol-fee (new-fee uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (asserts! (<= new-fee u1000) ERR_INVALID_PARAMS) ;; Max 10%
        (var-set protocol-fee-rate new-fee)
        (ok true)
    )
)

(define-public (set-treasury (new-treasury principal))
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (var-set treasury new-treasury)
        (ok true)
    )
)

(define-public (toggle-protocol (enabled bool))
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (var-set protocol-enabled enabled)
        (ok true)
    )
)

;; ========================================
;; Read-Only Functions
;; ========================================

(define-read-only (get-device (device-id (string-ascii 64)))
    (map-get? devices { device-id: device-id })
)

(define-read-only (get-digital-twin (twin-id (string-ascii 64)))
    (map-get? digital-twins { twin-id: twin-id })
)

(define-read-only (get-twin-snapshot (twin-id (string-ascii 64)) (block-height-val uint))
    (map-get? twin-data-snapshots { twin-id: twin-id, block-height: block-height-val })
)

(define-read-only (get-oracle-info (oracle principal))
    (map-get? authorized-oracles oracle)
)

(define-read-only (get-subscription (subscriber principal) (twin-id (string-ascii 64)))
    (map-get? data-access-subscriptions { subscriber: subscriber, twin-id: twin-id })
)

(define-read-only (get-twin-analytics (twin-id (string-ascii 64)))
    (map-get? twin-analytics { twin-id: twin-id })
)

(define-read-only (get-sync-group (group-id (string-ascii 64)))
    (map-get? sync-groups { group-id: group-id })
)

(define-read-only (get-proposal (proposal-id uint))
    (map-get? governance-proposals proposal-id)
)

(define-read-only (get-protocol-stats)
    (ok {
        total-devices: (var-get total-devices),
        total-twins: (var-get total-twins),
        protocol-enabled: (var-get protocol-enabled),
        protocol-fee-rate: (var-get protocol-fee-rate),
        treasury: (var-get treasury)
    })
)

(define-read-only (is-subscription-active (subscriber principal) (twin-id (string-ascii 64)))
    (match (map-get? data-access-subscriptions { subscriber: subscriber, twin-id: twin-id })
        subscription (ok (> (get expires-at subscription) stacks-block-height))
        (ok false)
    )
)

(define-read-only (get-device-reputation (device-id (string-ascii 64)))
    (match (map-get? devices { device-id: device-id })
        device (ok (get reputation-score device))
        ERR_NOT_FOUND
    )
)