;; title: CredChain
;; version: 1.0.0
;; summary: Blockchain credential validation protocol for skill certification
;; description: A decentralized credential validation system using staked validator
;;              networks and reputation scoring for professional competency recognition

;; ============================================
;; TRAITS
;; ============================================

;; ============================================
;; TOKEN DEFINITIONS
;; ============================================

;; Fungible token for staking and rewards
(define-fungible-token cred-token)

;; ============================================
;; CONSTANTS
;; ============================================

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-ALREADY-EXISTS (err u101))
(define-constant ERR-NOT-FOUND (err u102))
(define-constant ERR-INSUFFICIENT-STAKE (err u103))
(define-constant ERR-INVALID-STATUS (err u104))
(define-constant ERR-ALREADY-VALIDATED (err u105))
(define-constant ERR-SELF-VALIDATION (err u106))
(define-constant ERR-CREDENTIAL-EXPIRED (err u107))
(define-constant ERR-INSUFFICIENT-BALANCE (err u108))
(define-constant ERR-INVALID-AMOUNT (err u109))
(define-constant ERR-COOLDOWN-ACTIVE (err u110))

;; Configuration constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant MIN-VALIDATOR-STAKE u1000000) ;; Minimum stake to become validator (1M tokens)
(define-constant VALIDATION-THRESHOLD u3) ;; Minimum validations needed
(define-constant REPUTATION-DECAY-RATE u5) ;; 5% decay per period
(define-constant MAX-REPUTATION u10000) ;; Maximum reputation score
(define-constant INITIAL-REPUTATION u1000) ;; Starting reputation for new validators
(define-constant VALIDATION-REWARD u1000) ;; Tokens rewarded per validation
(define-constant UNSTAKE-COOLDOWN u144) ;; Blocks before unstaking (approx 24 hours)

;; Credential status constants
(define-constant STATUS-PENDING u0)
(define-constant STATUS-VALIDATED u1)
(define-constant STATUS-REJECTED u2)
(define-constant STATUS-REVOKED u3)

;; ============================================
;; DATA VARIABLES
;; ============================================

(define-data-var credential-id-nonce uint u0)
(define-data-var total-validators uint u0)
(define-data-var total-credentials uint u0)
(define-data-var contract-paused bool false)

;; ============================================
;; DATA MAPS
;; ============================================

;; Credential storage
(define-map credentials
    uint ;; credential-id
    {
        holder: principal,
        issuer: principal,
        skill-category: (string-ascii 64),
        skill-name: (string-ascii 128),
        skill-level: uint, ;; 1-5 scale
        issued-at: uint,
        expires-at: uint,
        status: uint,
        validation-count: uint,
        rejection-count: uint,
        metadata-hash: (buff 32) ;; IPFS or off-chain metadata hash
    }
)

;; Validator registry
(define-map validators
    principal
    {
        stake-amount: uint,
        reputation-score: uint,
        total-validations: uint,
        accurate-validations: uint,
        registered-at: uint,
        last-activity: uint,
        is-active: bool,
        unstake-requested-at: uint
    }
)

;; Track which validators validated which credentials
(define-map credential-validations
    { credential-id: uint, validator: principal }
    {
        validated: bool,
        approved: bool,
        validated-at: uint
    }
)

;; Holder's credentials list (credential count per holder)
(define-map holder-credential-count
    principal
    uint
)

;; Issuer authorization (who can issue credentials)
(define-map authorized-issuers
    principal
    {
        is-authorized: bool,
        authorized-at: uint,
        credentials-issued: uint,
        specializations: (string-ascii 256)
    }
)

;; Reputation history for validators
(define-map reputation-history
    { validator: principal, period: uint }
    uint
)

;; ============================================
;; PRIVATE FUNCTIONS
;; ============================================

;; Check if contract is paused
(define-private (is-contract-active)
    (not (var-get contract-paused))
)

;; Helper: Get minimum of two uints
(define-private (uint-min (a uint) (b uint))
    (if (<= a b) a b)
)

;; Helper: Get maximum of two uints
(define-private (uint-max (a uint) (b uint))
    (if (>= a b) a b)
)

;; Calculate weighted validation score
(define-private (calculate-validation-weight (validator-reputation uint))
    (/ (* validator-reputation u100) MAX-REPUTATION)
)

;; Update validator reputation after validation
(define-private (update-validator-reputation (validator principal) (accurate bool))
    (let (
        (validator-data (unwrap! (map-get? validators validator) ERR-NOT-FOUND))
        (current-rep (get reputation-score validator-data))
        (new-rep (if accurate
                    (uint-min MAX-REPUTATION (+ current-rep u50))
                    (if (>= current-rep u100)
                        (- current-rep u100)
                        u0)))
    )
        (ok (map-set validators validator
            (merge validator-data {
                reputation-score: new-rep,
                total-validations: (+ (get total-validations validator-data) u1),
                accurate-validations: (if accurate
                    (+ (get accurate-validations validator-data) u1)
                    (get accurate-validations validator-data)),
                last-activity: stacks-block-height
            })
        ))
    )
)

;; Mint reward tokens to validator
(define-private (reward-validator (validator principal) (amount uint))
    (ft-mint? cred-token amount validator)
)

;; ============================================
;; PUBLIC FUNCTIONS - ADMIN
;; ============================================

;; Pause/unpause contract (admin only)
(define-public (set-contract-paused (paused bool))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (ok (var-set contract-paused paused))
    )
)

;; Authorize a new credential issuer
(define-public (authorize-issuer (issuer principal) (specializations (string-ascii 256)))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (asserts! (is-none (map-get? authorized-issuers issuer)) ERR-ALREADY-EXISTS)
        (ok (map-set authorized-issuers issuer {
            is-authorized: true,
            authorized-at: stacks-block-height,
            credentials-issued: u0,
            specializations: specializations
        }))
    )
)

;; Revoke issuer authorization
(define-public (revoke-issuer (issuer principal))
    (let (
        (issuer-data (unwrap! (map-get? authorized-issuers issuer) ERR-NOT-FOUND))
    )
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (ok (map-set authorized-issuers issuer
            (merge issuer-data { is-authorized: false })
        ))
    )
)

;; Mint initial tokens (admin only, one-time setup)
(define-public (mint-initial-supply (recipient principal) (amount uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        (ft-mint? cred-token amount recipient)
    )
)

;; ============================================
;; PUBLIC FUNCTIONS - VALIDATOR OPERATIONS
;; ============================================

;; Register as a validator by staking tokens
(define-public (register-validator (stake-amount uint))
    (begin
        (asserts! (is-contract-active) ERR-NOT-AUTHORIZED)
        (asserts! (>= stake-amount MIN-VALIDATOR-STAKE) ERR-INSUFFICIENT-STAKE)
        (asserts! (is-none (map-get? validators tx-sender)) ERR-ALREADY-EXISTS)

        ;; Transfer stake to contract
        (try! (ft-transfer? cred-token stake-amount tx-sender (as-contract tx-sender)))

        ;; Register validator
        (map-set validators tx-sender {
            stake-amount: stake-amount,
            reputation-score: INITIAL-REPUTATION,
            total-validations: u0,
            accurate-validations: u0,
            registered-at: stacks-block-height,
            last-activity: stacks-block-height,
            is-active: true,
            unstake-requested-at: u0
        })

        (var-set total-validators (+ (var-get total-validators) u1))
        (ok true)
    )
)

;; Add more stake to validator position
(define-public (add-stake (amount uint))
    (let (
        (validator-data (unwrap! (map-get? validators tx-sender) ERR-NOT-FOUND))
    )
        (asserts! (is-contract-active) ERR-NOT-AUTHORIZED)
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)

        (try! (ft-transfer? cred-token amount tx-sender (as-contract tx-sender)))

        (ok (map-set validators tx-sender
            (merge validator-data {
                stake-amount: (+ (get stake-amount validator-data) amount)
            })
        ))
    )
)

;; Request unstaking (starts cooldown period)
(define-public (request-unstake)
    (let (
        (validator-data (unwrap! (map-get? validators tx-sender) ERR-NOT-FOUND))
    )
        (asserts! (is-contract-active) ERR-NOT-AUTHORIZED)
        (asserts! (get is-active validator-data) ERR-INVALID-STATUS)
        (asserts! (is-eq (get unstake-requested-at validator-data) u0) ERR-COOLDOWN-ACTIVE)

        (ok (map-set validators tx-sender
            (merge validator-data {
                unstake-requested-at: stacks-block-height,
                is-active: false
            })
        ))
    )
)

;; Complete unstaking after cooldown
(define-public (complete-unstake)
    (let (
        (caller tx-sender)
        (validator-data (unwrap! (map-get? validators tx-sender) ERR-NOT-FOUND))
        (unstake-block (get unstake-requested-at validator-data))
    )
        (asserts! (> unstake-block u0) ERR-INVALID-STATUS)
        (asserts! (>= stacks-block-height (+ unstake-block UNSTAKE-COOLDOWN)) ERR-COOLDOWN-ACTIVE)

        ;; Return staked tokens
        (try! (as-contract (ft-transfer? cred-token
            (get stake-amount validator-data)
            tx-sender
            caller)))

        ;; Remove validator
        (map-delete validators caller)
        (var-set total-validators (- (var-get total-validators) u1))
        (ok true)
    )
)

;; ============================================
;; PUBLIC FUNCTIONS - CREDENTIAL OPERATIONS
;; ============================================

;; Issue a new credential (authorized issuers only)
(define-public (issue-credential
    (holder principal)
    (skill-category (string-ascii 64))
    (skill-name (string-ascii 128))
    (skill-level uint)
    (validity-period uint)
    (metadata-hash (buff 32)))
    (let (
        (issuer-data (unwrap! (map-get? authorized-issuers tx-sender) ERR-NOT-AUTHORIZED))
        (new-id (+ (var-get credential-id-nonce) u1))
    )
        (asserts! (is-contract-active) ERR-NOT-AUTHORIZED)
        (asserts! (get is-authorized issuer-data) ERR-NOT-AUTHORIZED)
        (asserts! (and (>= skill-level u1) (<= skill-level u5)) ERR-INVALID-AMOUNT)

        ;; Create credential
        (map-set credentials new-id {
            holder: holder,
            issuer: tx-sender,
            skill-category: skill-category,
            skill-name: skill-name,
            skill-level: skill-level,
            issued-at: stacks-block-height,
            expires-at: (+ stacks-block-height validity-period),
            status: STATUS-PENDING,
            validation-count: u0,
            rejection-count: u0,
            metadata-hash: metadata-hash
        })

        ;; Update counters
        (var-set credential-id-nonce new-id)
        (var-set total-credentials (+ (var-get total-credentials) u1))

        ;; Update issuer stats
        (map-set authorized-issuers tx-sender
            (merge issuer-data {
                credentials-issued: (+ (get credentials-issued issuer-data) u1)
            })
        )

        ;; Update holder credential count
        (map-set holder-credential-count holder
            (+ (default-to u0 (map-get? holder-credential-count holder)) u1)
        )

        (ok new-id)
    )
)

;; Validate a credential (validators only)
(define-public (validate-credential (credential-id uint) (approve bool))
    (let (
        (credential (unwrap! (map-get? credentials credential-id) ERR-NOT-FOUND))
        (validator-data (unwrap! (map-get? validators tx-sender) ERR-NOT-FOUND))
        (validation-key { credential-id: credential-id, validator: tx-sender })
    )
        (asserts! (is-contract-active) ERR-NOT-AUTHORIZED)
        (asserts! (get is-active validator-data) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get status credential) STATUS-PENDING) ERR-INVALID-STATUS)
        (asserts! (not (is-eq (get holder credential) tx-sender)) ERR-SELF-VALIDATION)
        (asserts! (not (is-eq (get issuer credential) tx-sender)) ERR-SELF-VALIDATION)
        (asserts! (is-none (map-get? credential-validations validation-key)) ERR-ALREADY-VALIDATED)
        (asserts! (< stacks-block-height (get expires-at credential)) ERR-CREDENTIAL-EXPIRED)

        ;; Record validation
        (map-set credential-validations validation-key {
            validated: true,
            approved: approve,
            validated-at: stacks-block-height
        })

        ;; Update credential counts
        (let (
            (new-validation-count (if approve
                (+ (get validation-count credential) u1)
                (get validation-count credential)))
            (new-rejection-count (if approve
                (get rejection-count credential)
                (+ (get rejection-count credential) u1)))
            (new-status (if (>= new-validation-count VALIDATION-THRESHOLD)
                STATUS-VALIDATED
                (if (>= new-rejection-count VALIDATION-THRESHOLD)
                    STATUS-REJECTED
                    STATUS-PENDING)))
        )
            (map-set credentials credential-id
                (merge credential {
                    validation-count: new-validation-count,
                    rejection-count: new-rejection-count,
                    status: new-status
                })
            )

            ;; Reward validator
            (try! (reward-validator tx-sender VALIDATION-REWARD))

            ;; Update validator stats
            (map-set validators tx-sender
                (merge validator-data {
                    total-validations: (+ (get total-validations validator-data) u1),
                    last-activity: stacks-block-height
                })
            )

            (ok new-status)
        )
    )
)

;; Revoke a credential (issuer or admin only)
(define-public (revoke-credential (credential-id uint))
    (let (
        (credential (unwrap! (map-get? credentials credential-id) ERR-NOT-FOUND))
    )
        (asserts! (is-contract-active) ERR-NOT-AUTHORIZED)
        (asserts! (or
            (is-eq tx-sender (get issuer credential))
            (is-eq tx-sender CONTRACT-OWNER)) ERR-NOT-AUTHORIZED)
        (asserts! (not (is-eq (get status credential) STATUS-REVOKED)) ERR-INVALID-STATUS)

        (ok (map-set credentials credential-id
            (merge credential { status: STATUS-REVOKED })
        ))
    )
)

;; ============================================
;; READ ONLY FUNCTIONS
;; ============================================

;; Get credential details
(define-read-only (get-credential (credential-id uint))
    (map-get? credentials credential-id)
)

;; Get validator details
(define-read-only (get-validator (validator principal))
    (map-get? validators validator)
)

;; Check if principal is active validator
(define-read-only (is-active-validator (validator principal))
    (match (map-get? validators validator)
        validator-data (get is-active validator-data)
        false
    )
)

;; Get issuer details
(define-read-only (get-issuer (issuer principal))
    (map-get? authorized-issuers issuer)
)

;; Check if principal is authorized issuer
(define-read-only (is-authorized-issuer (issuer principal))
    (match (map-get? authorized-issuers issuer)
        issuer-data (get is-authorized issuer-data)
        false
    )
)

;; Get validation record
(define-read-only (get-validation (credential-id uint) (validator principal))
    (map-get? credential-validations { credential-id: credential-id, validator: validator })
)

;; Get credential status as string
(define-read-only (get-credential-status-name (status uint))
    (if (is-eq status STATUS-PENDING)
        "pending"
        (if (is-eq status STATUS-VALIDATED)
            "validated"
            (if (is-eq status STATUS-REJECTED)
                "rejected"
                (if (is-eq status STATUS-REVOKED)
                    "revoked"
                    "unknown"
                )
            )
        )
    )
)

;; Check if credential is valid (validated and not expired)
(define-read-only (is-credential-valid (credential-id uint))
    (match (map-get? credentials credential-id)
        credential (and
            (is-eq (get status credential) STATUS-VALIDATED)
            (< stacks-block-height (get expires-at credential)))
        false
    )
)

;; Get holder's credential count
(define-read-only (get-holder-credential-count (holder principal))
    (default-to u0 (map-get? holder-credential-count holder))
)

;; Get validator reputation score
(define-read-only (get-validator-reputation (validator principal))
    (match (map-get? validators validator)
        validator-data (get reputation-score validator-data)
        u0
    )
)

;; Get validator accuracy rate (percentage)
(define-read-only (get-validator-accuracy (validator principal))
    (match (map-get? validators validator)
        validator-data
            (if (is-eq (get total-validations validator-data) u0)
                u100
                (/ (* (get accurate-validations validator-data) u100)
                   (get total-validations validator-data)))
        u0
    )
)

;; Get total validators count
(define-read-only (get-total-validators)
    (var-get total-validators)
)

;; Get total credentials count
(define-read-only (get-total-credentials)
    (var-get total-credentials)
)

;; Get current credential ID nonce
(define-read-only (get-credential-nonce)
    (var-get credential-id-nonce)
)

;; Check if contract is paused
(define-read-only (is-paused)
    (var-get contract-paused)
)

;; Get token balance
(define-read-only (get-balance (account principal))
    (ft-get-balance cred-token account)
)

;; Get token supply
(define-read-only (get-total-supply)
    (ft-get-supply cred-token)
)

;; Get minimum validator stake requirement
(define-read-only (get-min-validator-stake)
    MIN-VALIDATOR-STAKE
)

;; Get validation threshold
(define-read-only (get-validation-threshold)
    VALIDATION-THRESHOLD
)
