;; Tritium Safety Monitor
;; Radioactive tritium handling and containment safety monitoring system
;; This contract monitors tritium safety protocols and environmental impact tracking

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-OWNER-ONLY (err u200))
(define-constant ERR-NOT-FOUND (err u201))
(define-constant ERR-INVALID-PARAMS (err u202))
(define-constant ERR-UNAUTHORIZED (err u203))
(define-constant ERR-FACILITY-EXISTS (err u204))
(define-constant ERR-INVALID-MEASUREMENT (err u205))
(define-constant ERR-SAFETY-VIOLATION (err u206))

;; Safety thresholds for tritium handling
(define-constant TRITIUM-CONCENTRATION-MAX u1000000) ;; Max safe concentration in Bq/m3
(define-constant RADIATION-DOSE-LIMIT u20000) ;; Annual dose limit in uSv
(define-constant CONTAINMENT-INTEGRITY-MIN u95) ;; Minimum 95% containment integrity
(define-constant ENVIRONMENTAL-RELEASE-MAX u1000) ;; Max environmental release in TBq/year
(define-constant EMERGENCY-THRESHOLD u75) ;; Emergency protocol activation threshold

;; Data Variables
(define-data-var monitoring-enabled bool true)
(define-data-var total-monitoring-stations uint u0)
(define-data-var safety-protocol-version uint u1)
(define-data-var emergency-contacts-count uint u0)

;; Data Maps
(define-map monitoring-stations
  { station-id: uint }
  {
    facility-name: (string-ascii 50),
    location: (string-ascii 100),
    operator: principal,
    installation-date: uint,
    last-inspection: uint,
    compliance-status: (string-ascii 20),
    certification-expiry: uint,
    active: bool
  }
)

(define-map tritium-measurements
  { station-id: uint, measurement-id: uint }
  {
    timestamp: uint,
    air-concentration: uint,
    water-concentration: uint,
    surface-contamination: uint,
    radiation-dose-rate: uint,
    containment-integrity: uint,
    environmental-release: uint,
    safety-violation: bool
  }
)

(define-map safety-protocols
  { protocol-id: uint }
  {
    name: (string-ascii 50),
    description: (string-ascii 200),
    activation-threshold: uint,
    response-time: uint,
    mandatory: bool,
    last-updated: uint
  }
)

(define-map compliance-records
  { station-id: uint, audit-date: uint }
  {
    auditor: principal,
    compliance-score: uint,
    violations-found: uint,
    corrective-actions: uint,
    certification-valid: bool,
    next-audit-due: uint
  }
)

(define-map emergency-contacts
  { contact-id: uint }
  {
    name: (string-ascii 50),
    role: (string-ascii 30),
    contact-info: (string-ascii 100),
    station-coverage: (list 10 uint),
    active: bool
  }
)

(define-map environmental-impact
  { station-id: uint, period: uint }
  {
    total-release: uint,
    air-pathway-dose: uint,
    water-pathway-dose: uint,
    soil-contamination: uint,
    vegetation-uptake: uint,
    public-dose-estimate: uint
  }
)

;; Private Functions

(define-private (calculate-safety-score
  (air-conc uint)
  (water-conc uint)
  (containment uint)
  (dose-rate uint)
)
  (let (
    (air-score (if (> air-conc TRITIUM-CONCENTRATION-MAX) u20 u5))
    (water-score (if (> water-conc (/ TRITIUM-CONCENTRATION-MAX u10)) u15 u3))
    (containment-score (if (< containment CONTAINMENT-INTEGRITY-MIN) u25 u5))
    (dose-score (if (> dose-rate RADIATION-DOSE-LIMIT) u30 u7))
  )
    (- u100 (+ air-score water-score containment-score dose-score))
  )
)

(define-private (is-safety-violation
  (air-conc uint)
  (water-conc uint)
  (containment uint)
  (dose-rate uint)
  (env-release uint)
)
  (or
    (> air-conc TRITIUM-CONCENTRATION-MAX)
    (> water-conc (/ TRITIUM-CONCENTRATION-MAX u10))
    (< containment CONTAINMENT-INTEGRITY-MIN)
    (> dose-rate RADIATION-DOSE-LIMIT)
    (> env-release ENVIRONMENTAL-RELEASE-MAX)
  )
)

(define-private (validate-measurement-data
  (air-conc uint)
  (water-conc uint)
  (surface-cont uint)
  (dose-rate uint)
  (containment uint)
  (env-release uint)
)
  (and
    (> air-conc u0)
    (> water-conc u0)
    (>= surface-cont u0)
    (>= dose-rate u0)
    (<= containment u100)
    (>= env-release u0)
  )
)

(define-private (trigger-emergency-protocol (station-id uint) (violation-type (string-ascii 50)))
  (let (
    (timestamp stacks-block-height)
  )
    ;; Log emergency activation - in real implementation would trigger external alerts
    (print {event: "emergency-protocol-activated", station: station-id, type: violation-type, time: timestamp})
    true
  )
)

;; Read-only Functions

(define-read-only (get-station-info (station-id uint))
  (map-get? monitoring-stations {station-id: station-id})
)

(define-read-only (get-latest-measurement (station-id uint))
  (let (
    (total-measurements (default-to u0 (get-measurement-count station-id)))
  )
    (if (> total-measurements u0)
      (map-get? tritium-measurements {station-id: station-id, measurement-id: total-measurements})
      none
    )
  )
)

(define-read-only (get-measurement-count (station-id uint))
  ;; This would be implemented with a counter map in a real system
  (some u0)
)

(define-read-only (get-compliance-record (station-id uint) (audit-date uint))
  (map-get? compliance-records {station-id: station-id, audit-date: audit-date})
)

(define-read-only (get-safety-protocol (protocol-id uint))
  (map-get? safety-protocols {protocol-id: protocol-id})
)

(define-read-only (get-environmental-impact (station-id uint) (period uint))
  (map-get? environmental-impact {station-id: station-id, period: period})
)

(define-read-only (is-station-compliant (station-id uint))
  (match (map-get? monitoring-stations {station-id: station-id})
    station-data
    (is-eq (get compliance-status station-data) "compliant")
    false
  )
)

(define-read-only (get-monitoring-overview)
  {
    enabled: (var-get monitoring-enabled),
    total-stations: (var-get total-monitoring-stations),
    protocol-version: (var-get safety-protocol-version),
    emergency-contacts: (var-get emergency-contacts-count)
  }
)

;; Public Functions

(define-public (register-monitoring-station
  (facility-name (string-ascii 50))
  (location (string-ascii 100))
  (operator principal)
  (certification-expiry uint)
)
  (let (
    (station-id (+ (var-get total-monitoring-stations) u1))
    (current-time stacks-block-height)
  )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (asserts! (is-none (map-get? monitoring-stations {station-id: station-id})) ERR-FACILITY-EXISTS)
    
    (map-set monitoring-stations
      {station-id: station-id}
      {
        facility-name: facility-name,
        location: location,
        operator: operator,
        installation-date: current-time,
        last-inspection: current-time,
        compliance-status: "pending",
        certification-expiry: certification-expiry,
        active: true
      }
    )
    
    (var-set total-monitoring-stations station-id)
    (ok station-id)
  )
)

(define-public (submit-tritium-measurement
  (station-id uint)
  (measurement-id uint)
  (air-concentration uint)
  (water-concentration uint)
  (surface-contamination uint)
  (radiation-dose-rate uint)
  (containment-integrity uint)
  (environmental-release uint)
)
  (let (
    (timestamp stacks-block-height)
    (safety-violation (is-safety-violation air-concentration water-concentration containment-integrity radiation-dose-rate environmental-release))
    (safety-score (calculate-safety-score air-concentration water-concentration containment-integrity radiation-dose-rate))
  )
    (asserts! (is-some (map-get? monitoring-stations {station-id: station-id})) ERR-NOT-FOUND)
    (asserts! (validate-measurement-data air-concentration water-concentration surface-contamination radiation-dose-rate containment-integrity environmental-release) ERR-INVALID-MEASUREMENT)
    
    (map-set tritium-measurements
      {station-id: station-id, measurement-id: measurement-id}
      {
        timestamp: timestamp,
        air-concentration: air-concentration,
        water-concentration: water-concentration,
        surface-contamination: surface-contamination,
        radiation-dose-rate: radiation-dose-rate,
        containment-integrity: containment-integrity,
        environmental-release: environmental-release,
        safety-violation: safety-violation
      }
    )
    
    ;; Update station compliance status based on measurement
    (if safety-violation
      (begin
        (update-station-compliance station-id "non-compliant")
        (trigger-emergency-protocol station-id "safety-violation")
      )
      (update-station-compliance station-id "compliant")
    )
    
    (ok {measurement-id: measurement-id, timestamp: timestamp, safety-score: safety-score, violation: safety-violation})
  )
)

(define-public (conduct-safety-audit
  (station-id uint)
  (compliance-score uint)
  (violations-found uint)
  (corrective-actions uint)
)
  (let (
    (audit-date stacks-block-height)
    (certification-valid (and (>= compliance-score u80) (is-eq violations-found u0)))
    (next-audit (+ audit-date u52560)) ;; Approximately 1 year in blocks
  )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (asserts! (is-some (map-get? monitoring-stations {station-id: station-id})) ERR-NOT-FOUND)
    (asserts! (<= compliance-score u100) ERR-INVALID-PARAMS)
    
    (map-set compliance-records
      {station-id: station-id, audit-date: audit-date}
      {
        auditor: tx-sender,
        compliance-score: compliance-score,
        violations-found: violations-found,
        corrective-actions: corrective-actions,
        certification-valid: certification-valid,
        next-audit-due: next-audit
      }
    )
    
    ;; Update station compliance status
    (if certification-valid
      (update-station-compliance station-id "compliant")
      (update-station-compliance station-id "non-compliant")
    )
    
    (ok {audit-date: audit-date, certification-valid: certification-valid, next-audit: next-audit})
  )
)

(define-public (update-safety-protocol
  (protocol-id uint)
  (name (string-ascii 50))
  (description (string-ascii 200))
  (activation-threshold uint)
  (response-time uint)
  (mandatory bool)
)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (asserts! (<= activation-threshold u100) ERR-INVALID-PARAMS)
    
    (map-set safety-protocols
      {protocol-id: protocol-id}
      {
        name: name,
        description: description,
        activation-threshold: activation-threshold,
        response-time: response-time,
        mandatory: mandatory,
        last-updated: stacks-block-height
      }
    )
    
    (ok protocol-id)
  )
)

(define-public (register-emergency-contact
  (name (string-ascii 50))
  (role (string-ascii 30))
  (contact-info (string-ascii 100))
  (station-coverage (list 10 uint))
)
  (let (
    (contact-id (+ (var-get emergency-contacts-count) u1))
  )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    
    (map-set emergency-contacts
      {contact-id: contact-id}
      {
        name: name,
        role: role,
        contact-info: contact-info,
        station-coverage: station-coverage,
        active: true
      }
    )
    
    (var-set emergency-contacts-count contact-id)
    (ok contact-id)
  )
)

(define-public (update-environmental-impact
  (station-id uint)
  (period uint)
  (total-release uint)
  (air-pathway-dose uint)
  (water-pathway-dose uint)
  (soil-contamination uint)
  (vegetation-uptake uint)
)
  (let (
    (public-dose (+ air-pathway-dose water-pathway-dose))
  )
    (asserts! (is-some (map-get? monitoring-stations {station-id: station-id})) ERR-NOT-FOUND)
    
    (map-set environmental-impact
      {station-id: station-id, period: period}
      {
        total-release: total-release,
        air-pathway-dose: air-pathway-dose,
        water-pathway-dose: water-pathway-dose,
        soil-contamination: soil-contamination,
        vegetation-uptake: vegetation-uptake,
        public-dose-estimate: public-dose
      }
    )
    
    (ok public-dose)
  )
)

(define-public (toggle-monitoring-system)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (var-set monitoring-enabled (not (var-get monitoring-enabled)))
    (ok (var-get monitoring-enabled))
  )
)

;; Private helper function
(define-private (update-station-compliance (station-id uint) (status (string-ascii 20)))
  (match (map-get? monitoring-stations {station-id: station-id})
    station-data
    (map-set monitoring-stations
      {station-id: station-id}
      (merge station-data {compliance-status: status, last-inspection: stacks-block-height})
    )
    false
  )
)

