;; Fusion Incident Claims
;; Automated compensation for containment failures and reactor safety incidents
;; This contract handles claim processing, validation, and automated payouts for fusion incidents

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-OWNER-ONLY (err u300))
(define-constant ERR-NOT-FOUND (err u301))
(define-constant ERR-INVALID-PARAMS (err u302))
(define-constant ERR-UNAUTHORIZED (err u303))
(define-constant ERR-INSUFFICIENT-FUNDS (err u304))
(define-constant ERR-CLAIM-EXISTS (err u305))
(define-constant ERR-CLAIM-EXPIRED (err u306))
(define-constant ERR-INVALID-CLAIM (err u307))
(define-constant ERR-PAYOUT-FAILED (err u308))

;; Claim severity levels and corresponding multipliers
(define-constant SEVERITY-MINOR u1)
(define-constant SEVERITY-MODERATE u2)
(define-constant SEVERITY-MAJOR u3)
(define-constant SEVERITY-CRITICAL u5)
(define-constant SEVERITY-CATASTROPHIC u10)

;; Payout limits and factors
(define-constant BASE-PAYOUT-AMOUNT u1000000) ;; Base amount in microSTX
(define-constant MAX-PAYOUT-AMOUNT u100000000) ;; Maximum payout amount
(define-constant CLAIM-EXPIRY-BLOCKS u144000) ;; ~1000 days in blocks
(define-constant ASSESSMENT-PERIOD-BLOCKS u1440) ;; ~10 days for assessment

;; Data Variables
(define-data-var total-claims uint u0)
(define-data-var total-payouts uint u0)
(define-data-var insurance-pool-balance uint u0)
(define-data-var claims-processing-active bool true)
(define-data-var assessment-required-threshold uint u50000000) ;; Claims above this amount require assessment

;; Data Maps
(define-map insurance-policies
  { policy-id: uint }
  {
    facility-id: uint,
    policyholder: principal,
    coverage-amount: uint,
    premium-paid: uint,
    policy-start: uint,
    policy-end: uint,
    active: bool,
    coverage-type: (string-ascii 50)
  }
)

(define-map incident-claims
  { claim-id: uint }
  {
    policy-id: uint,
    claimant: principal,
    incident-type: (string-ascii 50),
    severity-level: uint,
    estimated-damages: uint,
    claim-amount: uint,
    incident-date: uint,
    claim-date: uint,
    status: (string-ascii 20),
    assessment-required: bool,
    evidence-hash: (string-ascii 64)
  }
)

(define-map claim-assessments
  { claim-id: uint }
  {
    assessor: principal,
    assessment-date: uint,
    verified-damages: uint,
    approved-amount: uint,
    assessment-notes: (string-ascii 200),
    fraud-indicators: uint,
    approval-status: (string-ascii 20)
  }
)

(define-map claim-payouts
  { claim-id: uint }
  {
    payout-amount: uint,
    payout-date: uint,
    transaction-id: (string-ascii 64),
    recipient: principal,
    payout-method: (string-ascii 30)
  }
)

(define-map authorized-assessors
  principal
  {
    authorized: bool,
    specialization: (string-ascii 50),
    assessment-count: uint,
    average-rating: uint
  }
)

(define-map incident-types
  { type-id: uint }
  {
    name: (string-ascii 50),
    description: (string-ascii 200),
    base-multiplier: uint,
    requires-immediate-assessment: bool,
    max-coverage-percentage: uint
  }
)

(define-map premium-calculations
  { facility-id: uint }
  {
    base-premium: uint,
    risk-multiplier: uint,
    coverage-multiplier: uint,
    total-premium: uint,
    last-calculation: uint
  }
)

;; Private Functions

(define-private (calculate-claim-amount
  (estimated-damages uint)
  (severity-level uint)
  (coverage-amount uint)
  (incident-type-multiplier uint)
)
  (let (
    (base-calculation (* estimated-damages severity-level))
    (adjusted-amount (* base-calculation incident-type-multiplier))
    (final-amount (if (> adjusted-amount coverage-amount) coverage-amount adjusted-amount))
  )
    (if (> final-amount MAX-PAYOUT-AMOUNT)
      MAX-PAYOUT-AMOUNT
      final-amount
    )
  )
)

(define-private (is-policy-valid (policy-id uint) (current-block uint))
  (match (map-get? insurance-policies {policy-id: policy-id})
    policy-data
    (and
      (get active policy-data)
      (>= current-block (get policy-start policy-data))
      (<= current-block (get policy-end policy-data))
    )
    false
  )
)

(define-private (is-authorized-assessor (assessor principal))
  (default-to false
    (get authorized (map-get? authorized-assessors assessor))
  )
)

(define-private (validate-claim-data
  (policy-id uint)
  (incident-type (string-ascii 50))
  (severity-level uint)
  (estimated-damages uint)
  (incident-date uint)
)
  (and
    (> policy-id u0)
    (> estimated-damages u0)
    (<= severity-level SEVERITY-CATASTROPHIC)
    (>= severity-level SEVERITY-MINOR)
    (< incident-date stacks-block-height)
    (>= incident-date (- stacks-block-height CLAIM-EXPIRY-BLOCKS))
  )
)

(define-private (update-insurance-pool (amount uint) (operation (string-ascii 10)))
  (let (
    (current-balance (var-get insurance-pool-balance))
  )
    (if (is-eq operation "add")
      (var-set insurance-pool-balance (+ current-balance amount))
      (if (is-eq operation "subtract")
        (if (>= current-balance amount)
          (var-set insurance-pool-balance (- current-balance amount))
          false
        )
        false
      )
    )
  )
)

(define-private (process-automatic-payout (claim-id uint) (amount uint) (recipient principal))
  (let (
    (payout-date stacks-block-height)
  )
    (if (update-insurance-pool amount "subtract")
      (begin
        (map-set claim-payouts
          {claim-id: claim-id}
          {
            payout-amount: amount,
            payout-date: payout-date,
            transaction-id: "auto-generated",
            recipient: recipient,
            payout-method: "stx-transfer"
          }
        )
        (var-set total-payouts (+ (var-get total-payouts) amount))
        (ok amount)
      )
      ERR-INSUFFICIENT-FUNDS
    )
  )
)

;; Read-only Functions

(define-read-only (get-policy-info (policy-id uint))
  (map-get? insurance-policies {policy-id: policy-id})
)

(define-read-only (get-claim-info (claim-id uint))
  (map-get? incident-claims {claim-id: claim-id})
)

(define-read-only (get-claim-assessment (claim-id uint))
  (map-get? claim-assessments {claim-id: claim-id})
)

(define-read-only (get-claim-payout (claim-id uint))
  (map-get? claim-payouts {claim-id: claim-id})
)

(define-read-only (get-incident-type (type-id uint))
  (map-get? incident-types {type-id: type-id})
)

(define-read-only (get-claims-statistics)
  {
    total-claims: (var-get total-claims),
    total-payouts: (var-get total-payouts),
    pool-balance: (var-get insurance-pool-balance),
    processing-active: (var-get claims-processing-active)
  }
)

(define-read-only (is-claim-eligible (policy-id uint) (incident-date uint))
  (and
    (is-policy-valid policy-id stacks-block-height)
    (>= incident-date (- stacks-block-height CLAIM-EXPIRY-BLOCKS))
    (< incident-date stacks-block-height)
  )
)

(define-read-only (calculate-estimated-payout
  (policy-id uint)
  (estimated-damages uint)
  (severity-level uint)
  (incident-type-id uint)
)
  (match (map-get? insurance-policies {policy-id: policy-id})
    policy-data
    (match (map-get? incident-types {type-id: incident-type-id})
      incident-type-data
      (let (
        (coverage-amount (get coverage-amount policy-data))
        (type-multiplier (get base-multiplier incident-type-data))
      )
        (some (calculate-claim-amount estimated-damages severity-level coverage-amount type-multiplier))
      )
      none
    )
    none
  )
)

;; Public Functions

(define-public (create-insurance-policy
  (facility-id uint)
  (policyholder principal)
  (coverage-amount uint)
  (premium-amount uint)
  (policy-duration uint)
  (coverage-type (string-ascii 50))
)
  (let (
    (policy-id (+ (var-get total-claims) u1)) ;; Simple ID generation
    (policy-start stacks-block-height)
    (policy-end (+ policy-start policy-duration))
  )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (asserts! (> coverage-amount u0) ERR-INVALID-PARAMS)
    (asserts! (> premium-amount u0) ERR-INVALID-PARAMS)
    
    (map-set insurance-policies
      {policy-id: policy-id}
      {
        facility-id: facility-id,
        policyholder: policyholder,
        coverage-amount: coverage-amount,
        premium-paid: premium-amount,
        policy-start: policy-start,
        policy-end: policy-end,
        active: true,
        coverage-type: coverage-type
      }
    )
    
    (update-insurance-pool premium-amount "add")
    (ok policy-id)
  )
)

(define-public (submit-incident-claim
  (policy-id uint)
  (incident-type (string-ascii 50))
  (severity-level uint)
  (estimated-damages uint)
  (incident-date uint)
  (evidence-hash (string-ascii 64))
)
  (let (
    (claim-id (+ (var-get total-claims) u1))
    (claim-date stacks-block-height)
  )
    (asserts! (var-get claims-processing-active) ERR-UNAUTHORIZED)
    (asserts! (validate-claim-data policy-id incident-type severity-level estimated-damages incident-date) ERR-INVALID-CLAIM)
    (asserts! (is-claim-eligible policy-id incident-date) ERR-CLAIM-EXPIRED)
    (asserts! (is-none (map-get? incident-claims {claim-id: claim-id})) ERR-CLAIM-EXISTS)
    
    (match (map-get? insurance-policies {policy-id: policy-id})
      policy-data
      (let (
        (coverage-amount (get coverage-amount policy-data))
        (claim-amount (calculate-claim-amount estimated-damages severity-level coverage-amount u1))
        (assessment-required (> claim-amount (var-get assessment-required-threshold)))
      )
        (map-set incident-claims
          {claim-id: claim-id}
          {
            policy-id: policy-id,
            claimant: tx-sender,
            incident-type: incident-type,
            severity-level: severity-level,
            estimated-damages: estimated-damages,
            claim-amount: claim-amount,
            incident-date: incident-date,
            claim-date: claim-date,
            status: (if assessment-required "pending-assessment" "approved"),
            assessment-required: assessment-required,
            evidence-hash: evidence-hash
          }
        )
        
        (var-set total-claims claim-id)
        
        ;; Auto-process small claims
        (if assessment-required
          (ok {claim-id: claim-id, status: "pending-assessment", amount: claim-amount})
          (match (process-automatic-payout claim-id claim-amount tx-sender)
            payout-amount
            (begin
              (map-set incident-claims
                {claim-id: claim-id}
                (merge
                  (unwrap-panic (map-get? incident-claims {claim-id: claim-id}))
                  {status: "paid"}
                )
              )
              (ok {claim-id: claim-id, status: "paid", amount: payout-amount})
            )
            error
            (err error)
          )
        )
      )
      ERR-NOT-FOUND
    )
  )
)

(define-public (assess-claim
  (claim-id uint)
  (verified-damages uint)
  (approved-amount uint)
  (assessment-notes (string-ascii 200))
  (fraud-indicators uint)
  (approval-status (string-ascii 20))
)
  (let (
    (assessment-date stacks-block-height)
  )
    (asserts! (is-authorized-assessor tx-sender) ERR-UNAUTHORIZED)
    (asserts! (is-some (map-get? incident-claims {claim-id: claim-id})) ERR-NOT-FOUND)
    (asserts! (<= approved-amount MAX-PAYOUT-AMOUNT) ERR-INVALID-PARAMS)
    
    (map-set claim-assessments
      {claim-id: claim-id}
      {
        assessor: tx-sender,
        assessment-date: assessment-date,
        verified-damages: verified-damages,
        approved-amount: approved-amount,
        assessment-notes: assessment-notes,
        fraud-indicators: fraud-indicators,
        approval-status: approval-status
      }
    )
    
    ;; Update claim status
    (match (map-get? incident-claims {claim-id: claim-id})
      claim-data
      (begin
        (map-set incident-claims
          {claim-id: claim-id}
          (merge claim-data {status: approval-status})
        )
        
        ;; Process payout if approved
        (if (is-eq approval-status "approved")
          (match (process-automatic-payout claim-id approved-amount (get claimant claim-data))
            payout-amount
            (begin
              (map-set incident-claims
                {claim-id: claim-id}
                (merge claim-data {status: "paid"})
              )
              (ok {assessment-completed: true, payout-amount: payout-amount})
            )
            error
            (ok {assessment-completed: true, payout-amount: u0})
          )
          (ok {assessment-completed: true, payout-amount: u0})
        )
      )
      ERR-NOT-FOUND
    )
  )
)

(define-public (authorize-assessor
  (assessor principal)
  (specialization (string-ascii 50))
)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    
    (map-set authorized-assessors
      assessor
      {
        authorized: true,
        specialization: specialization,
        assessment-count: u0,
        average-rating: u0
      }
    )
    
    (ok true)
  )
)

(define-public (add-incident-type
  (type-id uint)
  (name (string-ascii 50))
  (description (string-ascii 200))
  (base-multiplier uint)
  (requires-immediate-assessment bool)
  (max-coverage-percentage uint)
)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (asserts! (<= max-coverage-percentage u100) ERR-INVALID-PARAMS)
    
    (map-set incident-types
      {type-id: type-id}
      {
        name: name,
        description: description,
        base-multiplier: base-multiplier,
        requires-immediate-assessment: requires-immediate-assessment,
        max-coverage-percentage: max-coverage-percentage
      }
    )
    
    (ok type-id)
  )
)

(define-public (fund-insurance-pool (amount uint))
  (begin
    (asserts! (> amount u0) ERR-INVALID-PARAMS)
    ;; In a real implementation, this would handle STX transfer
    (update-insurance-pool amount "add")
    (ok (var-get insurance-pool-balance))
  )
)

(define-public (toggle-claims-processing)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (var-set claims-processing-active (not (var-get claims-processing-active)))
    (ok (var-get claims-processing-active))
  )
)

(define-public (update-assessment-threshold (threshold uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (asserts! (> threshold u0) ERR-INVALID-PARAMS)
    (var-set assessment-required-threshold threshold)
    (ok threshold)
  )
)

