;; Plasma Containment Oracle
;; Fusion reactor plasma containment monitoring and magnetic field stability tracking
;; This contract monitors plasma containment integrity and provides risk assessment data

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-OWNER-ONLY (err u100))
(define-constant ERR-NOT-FOUND (err u101))
(define-constant ERR-INVALID-PARAMS (err u102))
(define-constant ERR-UNAUTHORIZED (err u103))
(define-constant ERR-FACILITY-EXISTS (err u104))
(define-constant ERR-INVALID-READING (err u105))

;; Risk assessment thresholds
(define-constant PLASMA-TEMP-CRITICAL u150000000) ;; 150 million Kelvin
(define-constant MAGNETIC-FIELD-MIN u50000) ;; 5 Tesla minimum
(define-constant CONTAINMENT-PRESSURE-MAX u1000000) ;; 10 bar maximum
(define-constant RISK-SCORE-CRITICAL u80)

;; Data Variables
(define-data-var monitoring-active bool true)
(define-data-var total-facilities uint u0)
(define-data-var alert-threshold uint u75)

;; Data Maps
(define-map facilities
  { facility-id: uint }
  {
    name: (string-ascii 50),
    location: (string-ascii 100),
    operator: principal,
    status: (string-ascii 20),
    last-update: uint,
    risk-score: uint,
    insurance-active: bool
  }
)

(define-map plasma-readings
  { facility-id: uint, timestamp: uint }
  {
    temperature: uint,
    density: uint,
    magnetic-field-strength: uint,
    containment-pressure: uint,
    stability-index: uint,
    anomaly-detected: bool
  }
)

(define-map authorized-oracles
  principal
  { authorized: bool, facility-access: (list 10 uint) }
)

(define-map facility-alerts
  { facility-id: uint }
  {
    active-alerts: uint,
    last-critical: uint,
    total-incidents: uint,
    containment-breaches: uint
  }
)

(define-map risk-assessments
  { facility-id: uint, assessment-date: uint }
  {
    overall-risk: uint,
    containment-risk: uint,
    magnetic-stability-risk: uint,
    operational-risk: uint,
    environmental-risk: uint,
    assessed-by: principal
  }
)

;; Private Functions

(define-private (calculate-risk-score 
  (temperature uint) 
  (magnetic-field uint) 
  (pressure uint) 
  (stability uint)
)
  (let (
    (temp-risk (if (> temperature PLASMA-TEMP-CRITICAL) u30 u10))
    (mag-risk (if (< magnetic-field MAGNETIC-FIELD-MIN) u25 u5))
    (pressure-risk (if (> pressure CONTAINMENT-PRESSURE-MAX) u20 u5))
    (stability-risk (- u100 stability))
  )
    (+ temp-risk mag-risk pressure-risk stability-risk)
  )
)

(define-private (is-authorized-oracle (oracle principal))
  (default-to false
    (get authorized (map-get? authorized-oracles oracle))
  )
)

(define-private (validate-reading-data 
  (temperature uint) 
  (density uint) 
  (magnetic-field uint) 
  (pressure uint) 
  (stability uint)
)
  (and
    (> temperature u0)
    (> density u0)
    (> magnetic-field u0)
    (> pressure u0)
    (<= stability u100)
  )
)

(define-private (update-facility-risk-score (facility-id uint) (new-score uint))
  (match (map-get? facilities {facility-id: facility-id})
    facility-data
    (map-set facilities
      {facility-id: facility-id}
      (merge facility-data {risk-score: new-score, last-update: stacks-block-height})
    )
    false
  )
)

;; Read-only Functions

(define-read-only (get-facility-info (facility-id uint))
  (map-get? facilities {facility-id: facility-id})
)

(define-read-only (get-latest-reading (facility-id uint))
  (match (map-get? facilities {facility-id: facility-id})
    facility-data
    (map-get? plasma-readings {facility-id: facility-id, timestamp: (get last-update facility-data)})
    none
  )
)

(define-read-only (get-risk-assessment (facility-id uint) (assessment-date uint))
  (map-get? risk-assessments {facility-id: facility-id, assessment-date: assessment-date})
)

(define-read-only (get-facility-alerts (facility-id uint))
  (map-get? facility-alerts {facility-id: facility-id})
)

(define-read-only (is-facility-critical (facility-id uint))
  (match (map-get? facilities {facility-id: facility-id})
    facility-data
    (>= (get risk-score facility-data) RISK-SCORE-CRITICAL)
    false
  )
)

(define-read-only (get-monitoring-status)
  {
    active: (var-get monitoring-active),
    total-facilities: (var-get total-facilities),
    alert-threshold: (var-get alert-threshold)
  }
)

;; Public Functions

(define-public (register-facility 
  (name (string-ascii 50)) 
  (location (string-ascii 100)) 
  (operator principal)
)
  (let (
    (facility-id (+ (var-get total-facilities) u1))
  )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (asserts! (is-none (map-get? facilities {facility-id: facility-id})) ERR-FACILITY-EXISTS)
    
    (map-set facilities
      {facility-id: facility-id}
      {
        name: name,
        location: location,
        operator: operator,
        status: "active",
        last-update: stacks-block-height,
        risk-score: u50,
        insurance-active: false
      }
    )
    
    (map-set facility-alerts
      {facility-id: facility-id}
      {
        active-alerts: u0,
        last-critical: u0,
        total-incidents: u0,
        containment-breaches: u0
      }
    )
    
    (var-set total-facilities facility-id)
    (ok facility-id)
  )
)

(define-public (authorize-oracle (oracle principal) (facility-ids (list 10 uint)))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    
    (map-set authorized-oracles
      oracle
      {authorized: true, facility-access: facility-ids}
    )
    
    (ok true)
  )
)

(define-public (submit-plasma-reading 
  (facility-id uint)
  (temperature uint)
  (density uint)
  (magnetic-field uint)
  (pressure uint)
  (stability uint)
)
  (let (
    (timestamp stacks-block-height)
    (risk-score (calculate-risk-score temperature magnetic-field pressure stability))
    (anomaly (or 
      (> temperature PLASMA-TEMP-CRITICAL)
      (< magnetic-field MAGNETIC-FIELD-MIN)
      (> pressure CONTAINMENT-PRESSURE-MAX)
      (< stability u60)
    ))
  )
    (asserts! (is-authorized-oracle tx-sender) ERR-UNAUTHORIZED)
    (asserts! (validate-reading-data temperature density magnetic-field pressure stability) ERR-INVALID-READING)
    (asserts! (is-some (map-get? facilities {facility-id: facility-id})) ERR-NOT-FOUND)
    
    (map-set plasma-readings
      {facility-id: facility-id, timestamp: timestamp}
      {
        temperature: temperature,
        density: density,
        magnetic-field-strength: magnetic-field,
        containment-pressure: pressure,
        stability-index: stability,
        anomaly-detected: anomaly
      }
    )
    
    (update-facility-risk-score facility-id risk-score)
    
    ;; Update alerts if anomaly detected
    (if anomaly
      (match (map-get? facility-alerts {facility-id: facility-id})
        alert-data
        (map-set facility-alerts
          {facility-id: facility-id}
          (merge alert-data {
            active-alerts: (+ (get active-alerts alert-data) u1),
            last-critical: timestamp,
            total-incidents: (+ (get total-incidents alert-data) u1)
          })
        )
        false
      )
      true
    )
    
    (ok {reading-timestamp: timestamp, risk-score: risk-score, anomaly: anomaly})
  )
)

(define-public (conduct-risk-assessment (facility-id uint))
  (let (
    (assessment-date stacks-block-height)
  )
    (asserts! (is-authorized-oracle tx-sender) ERR-UNAUTHORIZED)
    (asserts! (is-some (map-get? facilities {facility-id: facility-id})) ERR-NOT-FOUND)
    
    (match (get-latest-reading facility-id)
      reading-data
      (let (
        (containment-risk (if (get anomaly-detected reading-data) u75 u25))
        (magnetic-risk (if (< (get magnetic-field-strength reading-data) MAGNETIC-FIELD-MIN) u70 u20))
        (operational-risk u30)
        (environmental-risk u15)
        (overall-risk (/ (+ containment-risk magnetic-risk operational-risk environmental-risk) u4))
      )
        (map-set risk-assessments
          {facility-id: facility-id, assessment-date: assessment-date}
          {
            overall-risk: overall-risk,
            containment-risk: containment-risk,
            magnetic-stability-risk: magnetic-risk,
            operational-risk: operational-risk,
            environmental-risk: environmental-risk,
            assessed-by: tx-sender
          }
        )
        (ok overall-risk)
      )
      ERR-NOT-FOUND
    )
  )
)

(define-public (update-facility-status (facility-id uint) (status (string-ascii 20)))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (asserts! (is-some (map-get? facilities {facility-id: facility-id})) ERR-NOT-FOUND)
    
    (match (map-get? facilities {facility-id: facility-id})
      facility-data
      (begin
        (map-set facilities
          {facility-id: facility-id}
          (merge facility-data {status: status, last-update: stacks-block-height})
        )
        (ok true)
      )
      ERR-NOT-FOUND
    )
  )
)

(define-public (toggle-monitoring)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (var-set monitoring-active (not (var-get monitoring-active)))
    (ok (var-get monitoring-active))
  )
)

(define-public (set-alert-threshold (threshold uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (asserts! (<= threshold u100) ERR-INVALID-PARAMS)
    (var-set alert-threshold threshold)
    (ok threshold)
  )
)

