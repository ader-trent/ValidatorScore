;; title: ValidatorScore
;; version: 1.0.0
;; summary: Validator reputation oracle for network security assessment
;; description: Measures uptime, slashing events, and consensus participation
;;              with stake-weighted scoring for validator reputation management

;; =============================================
;; TRAITS
;; =============================================

;; =============================================
;; CONSTANTS
;; =============================================

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-VALIDATOR-NOT-FOUND (err u101))
(define-constant ERR-VALIDATOR-ALREADY-EXISTS (err u102))
(define-constant ERR-INVALID-STAKE (err u103))
(define-constant ERR-INVALID-SCORE (err u104))
(define-constant ERR-VALIDATOR-INACTIVE (err u105))
(define-constant ERR-INVALID-PARAMS (err u106))
(define-constant ERR-COOLDOWN-ACTIVE (err u107))

;; Scoring weights (in basis points, total = 10000)
(define-constant WEIGHT-UPTIME u4000)        ;; 40% weight for uptime
(define-constant WEIGHT-SLASHING u3000)      ;; 30% weight for slashing history
(define-constant WEIGHT-CONSENSUS u3000)     ;; 30% weight for consensus participation

;; Scoring parameters
(define-constant MAX-SCORE u10000)           ;; Maximum score (100.00%)
(define-constant MIN-SCORE u0)               ;; Minimum score (0%)
(define-constant SLASHING-PENALTY u1000)     ;; 10% penalty per slash event
(define-constant MAX-SLASHING-EVENTS u10)    ;; Cap slashing events for scoring

;; Stake thresholds for weighted scoring (in microSTX)
(define-constant MIN-STAKE u1000000)         ;; Minimum 1 STX stake
(define-constant STAKE-TIER-1 u100000000)    ;; 100 STX - Tier 1
(define-constant STAKE-TIER-2 u1000000000)   ;; 1000 STX - Tier 2
(define-constant STAKE-TIER-3 u10000000000)  ;; 10000 STX - Tier 3

;; Time-based constants
(define-constant BLOCKS-PER-DAY u144)        ;; Approximate blocks per day
(define-constant SLASHING-COOLDOWN u1008)    ;; ~7 days cooldown between slash reports

;; =============================================
;; DATA VARIABLES
;; =============================================

;; Contract owner
(define-data-var contract-owner principal tx-sender)

;; Oracle operators (authorized to update validator metrics)
(define-data-var oracle-count uint u0)

;; Global statistics
(define-data-var total-validators uint u0)
(define-data-var total-stake uint u0)
(define-data-var average-network-score uint u5000)

;; =============================================
;; DATA MAPS
;; =============================================

;; Validator core data
(define-map validators
    principal
    {
        stake: uint,                    ;; Staked amount in microSTX
        registered-block: uint,         ;; Block when validator registered
        is-active: bool,                ;; Whether validator is currently active
        last-updated: uint              ;; Last block when metrics were updated
    }
)

;; Validator performance metrics
(define-map validator-metrics
    principal
    {
        uptime-score: uint,             ;; Uptime percentage (0-10000 basis points)
        total-blocks-expected: uint,    ;; Total blocks validator should have participated
        total-blocks-participated: uint, ;; Actual blocks participated
        slashing-events: uint,          ;; Number of slashing events
        last-slash-block: uint,         ;; Block of last slashing event
        consensus-participations: uint, ;; Number of consensus rounds participated
        consensus-total: uint           ;; Total consensus rounds
    }
)

;; Computed validator scores (cached for efficiency)
(define-map validator-scores
    principal
    {
        composite-score: uint,          ;; Overall weighted score (0-10000)
        stake-weighted-score: uint,     ;; Score adjusted by stake tier
        last-computed: uint,            ;; Block when score was last computed
        score-history-avg: uint         ;; Rolling average of historical scores
    }
)

;; Oracle operators authorized to update metrics
(define-map oracles
    principal
    {
        is-authorized: bool,
        reports-submitted: uint,
        last-report-block: uint
    }
)

;; Validator reputation tiers based on score
(define-map reputation-tiers
    uint  ;; tier level (1-5)
    {
        min-score: uint,
        name: (string-ascii 20),
        stake-multiplier: uint  ;; Multiplier in basis points
    }
)

;; =============================================
;; AUTHORIZATION FUNCTIONS
;; =============================================

;; Check if caller is contract owner
(define-private (is-owner)
    (is-eq tx-sender (var-get contract-owner))
)

;; Check if caller is authorized oracle
(define-private (is-oracle (caller principal))
    (match (map-get? oracles caller)
        oracle-data (get is-authorized oracle-data)
        false
    )
)

;; =============================================
;; PUBLIC FUNCTIONS - ADMIN
;; =============================================

;; Transfer ownership
(define-public (transfer-ownership (new-owner principal))
    (begin
        (asserts! (is-owner) ERR-NOT-AUTHORIZED)
        (var-set contract-owner new-owner)
        (ok true)
    )
)

;; Add oracle operator
(define-public (add-oracle (oracle-address principal))
    (begin
        (asserts! (is-owner) ERR-NOT-AUTHORIZED)
        (map-set oracles oracle-address {
            is-authorized: true,
            reports-submitted: u0,
            last-report-block: u0
        })
        (var-set oracle-count (+ (var-get oracle-count) u1))
        (ok true)
    )
)

;; Remove oracle operator
(define-public (remove-oracle (oracle-address principal))
    (begin
        (asserts! (is-owner) ERR-NOT-AUTHORIZED)
        (match (map-get? oracles oracle-address)
            oracle-data
            (begin
                (map-set oracles oracle-address (merge oracle-data { is-authorized: false }))
                (var-set oracle-count (- (var-get oracle-count) u1))
                (ok true)
            )
            ERR-NOT-AUTHORIZED
        )
    )
)

;; =============================================
;; PUBLIC FUNCTIONS - VALIDATOR MANAGEMENT
;; =============================================

;; Register a new validator
(define-public (register-validator (validator principal) (initial-stake uint))
    (begin
        (asserts! (or (is-owner) (is-oracle tx-sender)) ERR-NOT-AUTHORIZED)
        (asserts! (is-none (map-get? validators validator)) ERR-VALIDATOR-ALREADY-EXISTS)
        (asserts! (>= initial-stake MIN-STAKE) ERR-INVALID-STAKE)

        ;; Set validator core data
        (map-set validators validator {
            stake: initial-stake,
            registered-block: stacks-block-height,
            is-active: true,
            last-updated: stacks-block-height
        })

        ;; Initialize metrics
        (map-set validator-metrics validator {
            uptime-score: MAX-SCORE,
            total-blocks-expected: u0,
            total-blocks-participated: u0,
            slashing-events: u0,
            last-slash-block: u0,
            consensus-participations: u0,
            consensus-total: u0
        })

        ;; Initialize scores
        (map-set validator-scores validator {
            composite-score: MAX-SCORE,
            stake-weighted-score: MAX-SCORE,
            last-computed: stacks-block-height,
            score-history-avg: MAX-SCORE
        })

        ;; Update global stats
        (var-set total-validators (+ (var-get total-validators) u1))
        (var-set total-stake (+ (var-get total-stake) initial-stake))

        (ok true)
    )
)

;; Update validator stake
(define-public (update-stake (validator principal) (new-stake uint))
    (begin
        (asserts! (or (is-owner) (is-oracle tx-sender)) ERR-NOT-AUTHORIZED)
        (asserts! (>= new-stake MIN-STAKE) ERR-INVALID-STAKE)

        (match (map-get? validators validator)
            validator-data
            (begin
                (var-set total-stake (- (+ (var-get total-stake) new-stake) (get stake validator-data)))
                (map-set validators validator (merge validator-data {
                    stake: new-stake,
                    last-updated: stacks-block-height
                }))
                (ok true)
            )
            ERR-VALIDATOR-NOT-FOUND
        )
    )
)

;; Deactivate validator
(define-public (deactivate-validator (validator principal))
    (begin
        (asserts! (or (is-owner) (is-oracle tx-sender)) ERR-NOT-AUTHORIZED)
        (match (map-get? validators validator)
            validator-data
            (begin
                (map-set validators validator (merge validator-data {
                    is-active: false,
                    last-updated: stacks-block-height
                }))
                (var-set total-validators (- (var-get total-validators) u1))
                (var-set total-stake (- (var-get total-stake) (get stake validator-data)))
                (ok true)
            )
            ERR-VALIDATOR-NOT-FOUND
        )
    )
)

;; Reactivate validator
(define-public (reactivate-validator (validator principal))
    (begin
        (asserts! (or (is-owner) (is-oracle tx-sender)) ERR-NOT-AUTHORIZED)
        (match (map-get? validators validator)
            validator-data
            (begin
                (asserts! (not (get is-active validator-data)) ERR-INVALID-PARAMS)
                (map-set validators validator (merge validator-data {
                    is-active: true,
                    last-updated: stacks-block-height
                }))
                (var-set total-validators (+ (var-get total-validators) u1))
                (var-set total-stake (+ (var-get total-stake) (get stake validator-data)))
                (ok true)
            )
            ERR-VALIDATOR-NOT-FOUND
        )
    )
)

;; =============================================
;; PUBLIC FUNCTIONS - METRICS REPORTING
;; =============================================

;; Report uptime metrics
(define-public (report-uptime
    (validator principal)
    (blocks-expected uint)
    (blocks-participated uint))
    (begin
        (asserts! (is-oracle tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (<= blocks-participated blocks-expected) ERR-INVALID-PARAMS)

        (match (map-get? validators validator)
            validator-data
            (begin
                (asserts! (get is-active validator-data) ERR-VALIDATOR-INACTIVE)

                (match (map-get? validator-metrics validator)
                    metrics
                    (let (
                        (new-total-expected (+ (get total-blocks-expected metrics) blocks-expected))
                        (new-total-participated (+ (get total-blocks-participated metrics) blocks-participated))
                        (new-uptime-score (if (> new-total-expected u0)
                            (/ (* new-total-participated MAX-SCORE) new-total-expected)
                            MAX-SCORE))
                    )
                        (map-set validator-metrics validator (merge metrics {
                            uptime-score: new-uptime-score,
                            total-blocks-expected: new-total-expected,
                            total-blocks-participated: new-total-participated
                        }))
                        (update-oracle-stats tx-sender)
                        (ok new-uptime-score)
                    )
                    ERR-VALIDATOR-NOT-FOUND
                )
            )
            ERR-VALIDATOR-NOT-FOUND
        )
    )
)

;; Report slashing event
(define-public (report-slashing (validator principal))
    (begin
        (asserts! (is-oracle tx-sender) ERR-NOT-AUTHORIZED)

        (match (map-get? validators validator)
            validator-data
            (begin
                (asserts! (get is-active validator-data) ERR-VALIDATOR-INACTIVE)

                (match (map-get? validator-metrics validator)
                    metrics
                    (begin
                        ;; Check cooldown period
                        (asserts! (> (- stacks-block-height (get last-slash-block metrics)) SLASHING-COOLDOWN)
                            ERR-COOLDOWN-ACTIVE)

                        (map-set validator-metrics validator (merge metrics {
                            slashing-events: (+ (get slashing-events metrics) u1),
                            last-slash-block: stacks-block-height
                        }))
                        (update-oracle-stats tx-sender)
                        (ok (+ (get slashing-events metrics) u1))
                    )
                    ERR-VALIDATOR-NOT-FOUND
                )
            )
            ERR-VALIDATOR-NOT-FOUND
        )
    )
)

;; Report consensus participation
(define-public (report-consensus
    (validator principal)
    (rounds-total uint)
    (rounds-participated uint))
    (begin
        (asserts! (is-oracle tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (<= rounds-participated rounds-total) ERR-INVALID-PARAMS)

        (match (map-get? validators validator)
            validator-data
            (begin
                (asserts! (get is-active validator-data) ERR-VALIDATOR-INACTIVE)

                (match (map-get? validator-metrics validator)
                    metrics
                    (begin
                        (map-set validator-metrics validator (merge metrics {
                            consensus-participations: (+ (get consensus-participations metrics) rounds-participated),
                            consensus-total: (+ (get consensus-total metrics) rounds-total)
                        }))
                        (update-oracle-stats tx-sender)
                        (ok true)
                    )
                    ERR-VALIDATOR-NOT-FOUND
                )
            )
            ERR-VALIDATOR-NOT-FOUND
        )
    )
)

;; =============================================
;; PUBLIC FUNCTIONS - SCORE COMPUTATION
;; =============================================

;; Compute and update validator's composite score
(define-public (compute-score (validator principal))
    (match (map-get? validators validator)
        validator-data
        (match (map-get? validator-metrics validator)
            metrics
            (let (
                ;; Calculate uptime component
                (uptime-component (/ (* (get uptime-score metrics) WEIGHT-UPTIME) MAX-SCORE))

                ;; Calculate slashing component (penalty based)
                (slash-count (get slashing-events metrics))
                (capped-slashes (if (> slash-count MAX-SLASHING-EVENTS) MAX-SLASHING-EVENTS slash-count))
                (slash-penalty (* capped-slashes SLASHING-PENALTY))
                (slashing-score (if (>= slash-penalty MAX-SCORE) u0 (- MAX-SCORE slash-penalty)))
                (slashing-component (/ (* slashing-score WEIGHT-SLASHING) MAX-SCORE))

                ;; Calculate consensus component
                (consensus-score (if (> (get consensus-total metrics) u0)
                    (/ (* (get consensus-participations metrics) MAX-SCORE) (get consensus-total metrics))
                    MAX-SCORE))
                (consensus-component (/ (* consensus-score WEIGHT-CONSENSUS) MAX-SCORE))

                ;; Composite score
                (composite (+ uptime-component (+ slashing-component consensus-component)))

                ;; Stake-weighted adjustment
                (stake (get stake validator-data))
                (stake-multiplier (get-stake-multiplier stake))
                (weighted-score (/ (* composite stake-multiplier) u10000))
            )
                (match (map-get? validator-scores validator)
                    current-scores
                    (let (
                        ;; Update rolling average (simple moving average with current)
                        (new-avg (/ (+ (get score-history-avg current-scores) composite) u2))
                    )
                        (map-set validator-scores validator {
                            composite-score: composite,
                            stake-weighted-score: weighted-score,
                            last-computed: stacks-block-height,
                            score-history-avg: new-avg
                        })
                        (ok { composite: composite, weighted: weighted-score })
                    )
                    (begin
                        (map-set validator-scores validator {
                            composite-score: composite,
                            stake-weighted-score: weighted-score,
                            last-computed: stacks-block-height,
                            score-history-avg: composite
                        })
                        (ok { composite: composite, weighted: weighted-score })
                    )
                )
            )
            ERR-VALIDATOR-NOT-FOUND
        )
        ERR-VALIDATOR-NOT-FOUND
    )
)

;; =============================================
;; READ-ONLY FUNCTIONS
;; =============================================

;; Get validator basic info
(define-read-only (get-validator (validator principal))
    (map-get? validators validator)
)

;; Get validator metrics
(define-read-only (get-validator-metrics (validator principal))
    (map-get? validator-metrics validator)
)

;; Get validator scores
(define-read-only (get-validator-scores (validator principal))
    (map-get? validator-scores validator)
)

;; Get complete validator profile
(define-read-only (get-validator-profile (validator principal))
    (let (
        (base-info (map-get? validators validator))
        (metrics (map-get? validator-metrics validator))
        (scores (map-get? validator-scores validator))
    )
        {
            info: base-info,
            metrics: metrics,
            scores: scores
        }
    )
)

;; Get validator reputation tier
(define-read-only (get-reputation-tier (validator principal))
    (match (map-get? validator-scores validator)
        scores
        (let ((score (get composite-score scores)))
            (if (>= score u9000)
                (some { tier: u5, name: "Elite", min-score: u9000 })
                (if (>= score u7500)
                    (some { tier: u4, name: "Trusted", min-score: u7500 })
                    (if (>= score u5000)
                        (some { tier: u3, name: "Standard", min-score: u5000 })
                        (if (>= score u2500)
                            (some { tier: u2, name: "Probation", min-score: u2500 })
                            (some { tier: u1, name: "At Risk", min-score: u0 })
                        )
                    )
                )
            )
        )
        none
    )
)

;; Check if validator is in good standing
(define-read-only (is-good-standing (validator principal))
    (match (map-get? validator-scores validator)
        scores (>= (get composite-score scores) u5000)
        false
    )
)

;; Get oracle info
(define-read-only (get-oracle (oracle-address principal))
    (map-get? oracles oracle-address)
)

;; Get global statistics
(define-read-only (get-global-stats)
    {
        total-validators: (var-get total-validators),
        total-stake: (var-get total-stake),
        average-score: (var-get average-network-score),
        oracle-count: (var-get oracle-count)
    }
)

;; Get contract owner
(define-read-only (get-owner)
    (var-get contract-owner)
)

;; Calculate stake multiplier based on tier
(define-read-only (get-stake-multiplier (stake uint))
    (if (>= stake STAKE-TIER-3)
        u12000  ;; 120% multiplier
        (if (>= stake STAKE-TIER-2)
            u11000  ;; 110% multiplier
            (if (>= stake STAKE-TIER-1)
                u10500  ;; 105% multiplier
                u10000  ;; 100% (no bonus)
            )
        )
    )
)

;; Calculate uptime percentage (human readable)
(define-read-only (get-uptime-percentage (validator principal))
    (match (map-get? validator-metrics validator)
        metrics
        (if (> (get total-blocks-expected metrics) u0)
            (some (/ (* (get total-blocks-participated metrics) u10000) (get total-blocks-expected metrics)))
            (some u10000)
        )
        none
    )
)

;; Calculate consensus participation rate
(define-read-only (get-consensus-rate (validator principal))
    (match (map-get? validator-metrics validator)
        metrics
        (if (> (get consensus-total metrics) u0)
            (some (/ (* (get consensus-participations metrics) u10000) (get consensus-total metrics)))
            (some u10000)
        )
        none
    )
)

;; Check if address is authorized oracle
(define-read-only (is-authorized-oracle (address principal))
    (is-oracle address)
)

;; =============================================
;; PRIVATE FUNCTIONS
;; =============================================

;; Update oracle statistics after report
(define-private (update-oracle-stats (oracle-address principal))
    (match (map-get? oracles oracle-address)
        oracle-data
        (map-set oracles oracle-address (merge oracle-data {
            reports-submitted: (+ (get reports-submitted oracle-data) u1),
            last-report-block: stacks-block-height
        }))
        false
    )
)
