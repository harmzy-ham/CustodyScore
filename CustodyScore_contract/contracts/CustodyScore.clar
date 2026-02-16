;; title: CustodyScore
;; version: 1.0.0
;; summary: Custody agent reputation contract measuring transaction completion rates, dispute resolution fairness, and fund handling security
;; description: This contract tracks custody agents' performance through time-locked scoring mechanisms

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-value (err u103))
(define-constant err-time-locked (err u104))
(define-constant err-unauthorized (err u105))

;; Score calculation constants
(define-constant base-score u1000)
(define-constant max-score u10000)
(define-constant min-score u0)
(define-constant score-lock-period u144) ;; ~24 hours in blocks (10 min blocks)

;; data vars
(define-data-var total-agents uint u0)
(define-data-var total-transactions uint u0)

;; data maps

;; Custody agent profile
(define-map agents
    { agent: principal }
    {
        registered-at: uint,
        total-transactions: uint,
        completed-transactions: uint,
        failed-transactions: uint,
        total-disputes: uint,
        disputes-resolved-fairly: uint,
        security-incidents: uint,
        score: uint,
        last-score-update: uint,
        is-active: bool
    }
)

;; Transaction records
(define-map transactions
    { tx-id: uint }
    {
        agent: principal,
        initiator: principal,
        amount: uint,
        created-at: uint,
        completed-at: (optional uint),
        status: (string-ascii 20),
        disputed: bool
    }
)

;; Dispute records
(define-map disputes
    { dispute-id: uint }
    {
        tx-id: uint,
        agent: principal,
        complainant: principal,
        created-at: uint,
        resolved-at: (optional uint),
        resolution: (string-ascii 50),
        fair-resolution: bool
    }
)

;; Score history for time-locked updates
(define-map score-history
    { agent: principal, timestamp: uint }
    {
        score: uint,
        reason: (string-ascii 100)
    }
)

;; Counters
(define-data-var next-tx-id uint u0)
(define-data-var next-dispute-id uint u0)

;; private functions

;; Calculate completion rate (percentage with 2 decimals: 9500 = 95.00%)
(define-private (calculate-completion-rate (completed uint) (total uint))
    (if (is-eq total u0)
        u0
        (/ (* completed u10000) total)
    )
)

;; Calculate dispute resolution rate
(define-private (calculate-dispute-resolution-rate (fair uint) (total uint))
    (if (is-eq total u0)
        u10000 ;; Perfect score if no disputes
        (/ (* fair u10000) total)
    )
)

;; Calculate security score (deductions for incidents)
(define-private (calculate-security-score (incidents uint))
    (let (
        (deduction (* incidents u500))
    )
        (if (>= deduction max-score)
            min-score
            (- max-score deduction)
        )
    )
)

;; Calculate overall agent score
(define-private (calculate-agent-score
    (completion-rate uint)
    (dispute-rate uint)
    (security-score uint))
    (let (
        ;; Weight: 40% completion, 35% dispute resolution, 25% security
        (weighted-completion (/ (* completion-rate u40) u100))
        (weighted-dispute (/ (* dispute-rate u35) u100))
        (weighted-security (/ (* security-score u25) u100))
        (total-score (+ (+ weighted-completion weighted-dispute) weighted-security))
    )
        (if (> total-score max-score)
            max-score
            total-score
        )
    )
)

;; Update agent score with time-lock check
(define-private (update-agent-score-internal (agent principal))
    (let (
        (agent-data (unwrap! (map-get? agents {agent: agent}) err-not-found))
        (current-block stacks-block-height)
        (last-update (get last-score-update agent-data))
    )
        ;; Check if score update is time-locked
        (asserts! (>= (- current-block last-update) score-lock-period) err-time-locked)

        (let (
            (completion-rate (calculate-completion-rate
                (get completed-transactions agent-data)
                (get total-transactions agent-data)))
            (dispute-rate (calculate-dispute-resolution-rate
                (get disputes-resolved-fairly agent-data)
                (get total-disputes agent-data)))
            (security-score (calculate-security-score
                (get security-incidents agent-data)))
            (new-score (calculate-agent-score completion-rate dispute-rate security-score))
        )
            ;; Update agent score
            (map-set agents
                {agent: agent}
                (merge agent-data {
                    score: new-score,
                    last-score-update: current-block
                })
            )

            ;; Record in score history
            (map-set score-history
                {agent: agent, timestamp: current-block}
                {
                    score: new-score,
                    reason: "Periodic score update"
                }
            )

            (ok new-score)
        )
    )
)

;; public functions

;; Register a new custody agent
(define-public (register-agent)
    (let (
        (agent tx-sender)
        (existing-agent (map-get? agents {agent: agent}))
    )
        (asserts! (is-none existing-agent) err-already-exists)

        (map-set agents
            {agent: agent}
            {
                registered-at: stacks-block-height,
                total-transactions: u0,
                completed-transactions: u0,
                failed-transactions: u0,
                total-disputes: u0,
                disputes-resolved-fairly: u0,
                security-incidents: u0,
                score: base-score,
                last-score-update: stacks-block-height,
                is-active: true
            }
        )

        (var-set total-agents (+ (var-get total-agents) u1))
        (ok true)
    )
)

;; Create a new transaction
(define-public (create-transaction (agent principal) (amount uint))
    (let (
        (tx-id (var-get next-tx-id))
        (agent-data (unwrap! (map-get? agents {agent: agent}) err-not-found))
    )
        (asserts! (> amount u0) err-invalid-value)
        (asserts! (get is-active agent-data) err-unauthorized)

        (map-set transactions
            {tx-id: tx-id}
            {
                agent: agent,
                initiator: tx-sender,
                amount: amount,
                created-at: stacks-block-height,
                completed-at: none,
                status: "pending",
                disputed: false
            }
        )

        ;; Update agent transaction count
        (map-set agents
            {agent: agent}
            (merge agent-data {
                total-transactions: (+ (get total-transactions agent-data) u1)
            })
        )

        (var-set next-tx-id (+ tx-id u1))
        (var-set total-transactions (+ (var-get total-transactions) u1))
        (ok tx-id)
    )
)

;; Complete a transaction
(define-public (complete-transaction (tx-id uint))
    (let (
        (tx-data (unwrap! (map-get? transactions {tx-id: tx-id}) err-not-found))
        (agent (get agent tx-data))
        (agent-data (unwrap! (map-get? agents {agent: agent}) err-not-found))
    )
        (asserts! (or (is-eq tx-sender agent) (is-eq tx-sender (get initiator tx-data))) err-unauthorized)
        (asserts! (is-eq (get status tx-data) "pending") err-invalid-value)

        ;; Update transaction
        (map-set transactions
            {tx-id: tx-id}
            (merge tx-data {
                completed-at: (some stacks-block-height),
                status: "completed"
            })
        )

        ;; Update agent stats
        (map-set agents
            {agent: agent}
            (merge agent-data {
                completed-transactions: (+ (get completed-transactions agent-data) u1)
            })
        )

        (ok true)
    )
)

;; Fail a transaction
(define-public (fail-transaction (tx-id uint))
    (let (
        (tx-data (unwrap! (map-get? transactions {tx-id: tx-id}) err-not-found))
        (agent (get agent tx-data))
        (agent-data (unwrap! (map-get? agents {agent: agent}) err-not-found))
    )
        (asserts! (or (is-eq tx-sender agent) (is-eq tx-sender contract-owner)) err-unauthorized)
        (asserts! (is-eq (get status tx-data) "pending") err-invalid-value)

        ;; Update transaction
        (map-set transactions
            {tx-id: tx-id}
            (merge tx-data {
                completed-at: (some stacks-block-height),
                status: "failed"
            })
        )

        ;; Update agent stats
        (map-set agents
            {agent: agent}
            (merge agent-data {
                failed-transactions: (+ (get failed-transactions agent-data) u1)
            })
        )

        (ok true)
    )
)

;; Create a dispute
(define-public (create-dispute (tx-id uint))
    (let (
        (tx-data (unwrap! (map-get? transactions {tx-id: tx-id}) err-not-found))
        (dispute-id (var-get next-dispute-id))
        (agent (get agent tx-data))
        (agent-data (unwrap! (map-get? agents {agent: agent}) err-not-found))
    )
        (asserts! (is-eq tx-sender (get initiator tx-data)) err-unauthorized)
        (asserts! (not (get disputed tx-data)) err-already-exists)

        ;; Create dispute record
        (map-set disputes
            {dispute-id: dispute-id}
            {
                tx-id: tx-id,
                agent: agent,
                complainant: tx-sender,
                created-at: stacks-block-height,
                resolved-at: none,
                resolution: "",
                fair-resolution: false
            }
        )

        ;; Mark transaction as disputed
        (map-set transactions
            {tx-id: tx-id}
            (merge tx-data {disputed: true})
        )

        ;; Update agent dispute count
        (map-set agents
            {agent: agent}
            (merge agent-data {
                total-disputes: (+ (get total-disputes agent-data) u1)
            })
        )

        (var-set next-dispute-id (+ dispute-id u1))
        (ok dispute-id)
    )
)

;; Resolve a dispute (only contract owner)
(define-public (resolve-dispute (dispute-id uint) (resolution (string-ascii 50)) (fair bool))
    (let (
        (dispute-data (unwrap! (map-get? disputes {dispute-id: dispute-id}) err-not-found))
        (agent (get agent dispute-data))
        (agent-data (unwrap! (map-get? agents {agent: agent}) err-not-found))
    )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (is-none (get resolved-at dispute-data)) err-invalid-value)

        ;; Update dispute
        (map-set disputes
            {dispute-id: dispute-id}
            (merge dispute-data {
                resolved-at: (some stacks-block-height),
                resolution: resolution,
                fair-resolution: fair
            })
        )

        ;; Update agent stats if resolution was fair
        (if fair
            (map-set agents
                {agent: agent}
                (merge agent-data {
                    disputes-resolved-fairly: (+ (get disputes-resolved-fairly agent-data) u1)
                })
            )
            true
        )

        (ok true)
    )
)

;; Report a security incident (only contract owner)
(define-public (report-security-incident (agent principal))
    (let (
        (agent-data (unwrap! (map-get? agents {agent: agent}) err-not-found))
    )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)

        (map-set agents
            {agent: agent}
            (merge agent-data {
                security-incidents: (+ (get security-incidents agent-data) u1)
            })
        )

        (ok true)
    )
)

;; Update agent score (time-locked)
(define-public (update-agent-score (agent principal))
    (update-agent-score-internal agent)
)

;; Deactivate an agent (only contract owner)
(define-public (deactivate-agent (agent principal))
    (let (
        (agent-data (unwrap! (map-get? agents {agent: agent}) err-not-found))
    )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)

        (map-set agents
            {agent: agent}
            (merge agent-data {is-active: false})
        )

        (ok true)
    )
)

;; Reactivate an agent (only contract owner)
(define-public (reactivate-agent (agent principal))
    (let (
        (agent-data (unwrap! (map-get? agents {agent: agent}) err-not-found))
    )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)

        (map-set agents
            {agent: agent}
            (merge agent-data {is-active: true})
        )

        (ok true)
    )
)

;; read only functions

;; Get agent details
(define-read-only (get-agent (agent principal))
    (map-get? agents {agent: agent})
)

;; Get transaction details
(define-read-only (get-transaction (tx-id uint))
    (map-get? transactions {tx-id: tx-id})
)

;; Get dispute details
(define-read-only (get-dispute (dispute-id uint))
    (map-get? disputes {dispute-id: dispute-id})
)

;; Get agent score
(define-read-only (get-agent-score (agent principal))
    (match (map-get? agents {agent: agent})
        agent-data (ok (get score agent-data))
        err-not-found
    )
)

;; Get completion rate for an agent
(define-read-only (get-completion-rate (agent principal))
    (match (map-get? agents {agent: agent})
        agent-data (ok (calculate-completion-rate
            (get completed-transactions agent-data)
            (get total-transactions agent-data)))
        err-not-found
    )
)

;; Get dispute resolution rate for an agent
(define-read-only (get-dispute-resolution-rate (agent principal))
    (match (map-get? agents {agent: agent})
        agent-data (ok (calculate-dispute-resolution-rate
            (get disputes-resolved-fairly agent-data)
            (get total-disputes agent-data)))
        err-not-found
    )
)

;; Get score history
(define-read-only (get-score-history (agent principal) (timestamp uint))
    (map-get? score-history {agent: agent, timestamp: timestamp})
)

;; Get total agents
(define-read-only (get-total-agents)
    (ok (var-get total-agents))
)

;; Get total transactions
(define-read-only (get-total-transactions)
    (ok (var-get total-transactions))
)

;; Check if agent can update score (time-lock check)
(define-read-only (can-update-score (agent principal))
    (match (map-get? agents {agent: agent})
        agent-data
            (let (
                (current-block stacks-block-height)
                (last-update (get last-score-update agent-data))
            )
                (ok (>= (- current-block last-update) score-lock-period))
            )
        err-not-found
    )
)
