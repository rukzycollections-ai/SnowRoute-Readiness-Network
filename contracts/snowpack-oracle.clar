;; title: snowpack-oracle
;; version: 1.0.0
;; summary: Fuse radar, sensors, and crowd reports to estimate snow accumulation
;; description: Multi-source data fusion oracle for real-time snow depth tracking and accumulation estimates

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-unauthorized (err u202))
(define-constant err-invalid-data (err u203))
(define-constant err-stale-data (err u204))
(define-constant err-source-exists (err u205))

;; Data source types
(define-constant source-radar u1)
(define-constant source-sensor u2)
(define-constant source-crowd u3)

;; Data staleness threshold (blocks)
(define-constant max-data-age u144) ;; ~24 hours assuming 10min blocks

;; Confidence thresholds
(define-constant min-confidence u50)
(define-constant high-confidence u80)

;; data vars
(define-data-var report-id-nonce uint u0)
(define-data-var total-reports uint u0)
(define-data-var authorized-reporters (list 100 principal) (list))
(define-data-var oracle-admin principal tx-sender)

;; data maps
(define-map snow-reports
  uint
  {
    location: (string-ascii 200),
    depth-cm: uint,
    source-type: uint,
    reporter: principal,
    timestamp: uint,
    confidence: uint,
    is-verified: bool
  }
)

(define-map location-accumulation
  (string-ascii 200)
  {
    current-depth: uint,
    last-updated: uint,
    report-count: uint,
    weighted-average: uint,
    highest-depth: uint,
    lowest-depth: uint
  }
)

(define-map source-statistics
  { source-type: uint }
  {
    total-reports: uint,
    verified-reports: uint,
    average-confidence: uint
  }
)

(define-map reporter-reputation
  principal
  {
    total-submissions: uint,
    verified-submissions: uint,
    accuracy-score: uint,
    last-submission: uint
  }
)

(define-map location-alerts
  (string-ascii 200)
  {
    alert-level: uint,
    threshold-exceeded: bool,
    last-alert: uint
  }
)

;; private functions
(define-private (is-authorized-reporter (caller principal))
  (or 
    (is-eq caller contract-owner)
    (is-eq caller (var-get oracle-admin))
    (is-some (index-of (var-get authorized-reporters) caller))
  )
)

(define-private (is-valid-source-type (source-type uint))
  (and (>= source-type source-radar) (<= source-type source-crowd))
)

(define-private (is-data-fresh (timestamp uint))
  (< (- stacks-block-height timestamp) max-data-age)
)

(define-private (calculate-weighted-depth (existing-depth uint) (new-depth uint) (confidence uint))
  (let
    (
      (weight (/ confidence u100))
      (inverse-weight (- u1 weight))
    )
    (+ (* existing-depth inverse-weight) (* new-depth weight))
  )
)

(define-private (update-source-stats (source-type uint) (is-verified bool))
  (let
    (
      (current-stats (default-to 
        { total-reports: u0, verified-reports: u0, average-confidence: u0 }
        (map-get? source-statistics { source-type: source-type })
      ))
      (new-total (+ (get total-reports current-stats) u1))
      (new-verified (if is-verified 
        (+ (get verified-reports current-stats) u1)
        (get verified-reports current-stats)
      ))
    )
    (map-set source-statistics
      { source-type: source-type }
      {
        total-reports: new-total,
        verified-reports: new-verified,
        average-confidence: (get average-confidence current-stats)
      }
    )
  )
)

(define-private (update-reporter-reputation (reporter principal) (is-verified bool))
  (let
    (
      (current-rep (default-to
        { total-submissions: u0, verified-submissions: u0, accuracy-score: u50, last-submission: u0 }
        (map-get? reporter-reputation reporter)
      ))
      (new-total (+ (get total-submissions current-rep) u1))
      (new-verified (if is-verified
        (+ (get verified-submissions current-rep) u1)
        (get verified-submissions current-rep)
      ))
      (new-accuracy (if (> new-total u0)
        (/ (* new-verified u100) new-total)
        u50
      ))
    )
    (map-set reporter-reputation reporter
      {
        total-submissions: new-total,
        verified-submissions: new-verified,
        accuracy-score: new-accuracy,
        last-submission: stacks-block-height
      }
    )
  )
)

;; public functions
(define-public (submit-snow-report
  (location (string-ascii 200))
  (depth-cm uint)
  (source-type uint)
  (confidence uint)
)
  (let
    (
      (new-report-id (+ (var-get report-id-nonce) u1))
      (caller tx-sender)
    )
    (asserts! (is-authorized-reporter caller) err-unauthorized)
    (asserts! (is-valid-source-type source-type) err-invalid-data)
    (asserts! (<= confidence u100) err-invalid-data)
    (asserts! (>= confidence min-confidence) err-invalid-data)
    
    (map-set snow-reports new-report-id
      {
        location: location,
        depth-cm: depth-cm,
        source-type: source-type,
        reporter: caller,
        timestamp: stacks-block-height,
        confidence: confidence,
        is-verified: false
      }
    )
    
    (var-set report-id-nonce new-report-id)
    (var-set total-reports (+ (var-get total-reports) u1))
    (update-source-stats source-type false)
    (update-reporter-reputation caller false)
    
    (ok new-report-id)
  )
)

(define-public (update-location-accumulation
  (location (string-ascii 200))
  (depth-cm uint)
  (confidence uint)
)
  (let
    (
      (existing-data (map-get? location-accumulation location))
    )
    (asserts! (is-authorized-reporter tx-sender) err-unauthorized)
    
    (match existing-data
      current-data
      (let
        (
          (new-weighted (calculate-weighted-depth (get current-depth current-data) depth-cm confidence))
          (new-count (+ (get report-count current-data) u1))
        )
        (map-set location-accumulation location
          {
            current-depth: depth-cm,
            last-updated: stacks-block-height,
            report-count: new-count,
            weighted-average: new-weighted,
            highest-depth: (if (> depth-cm (get highest-depth current-data)) 
              depth-cm 
              (get highest-depth current-data)
            ),
            lowest-depth: (if (< depth-cm (get lowest-depth current-data))
              depth-cm
              (get lowest-depth current-data)
            )
          }
        )
      )
      (map-set location-accumulation location
        {
          current-depth: depth-cm,
          last-updated: stacks-block-height,
          report-count: u1,
          weighted-average: depth-cm,
          highest-depth: depth-cm,
          lowest-depth: depth-cm
        }
      )
    )
    
    (ok true)
  )
)

(define-public (verify-report (report-id uint))
  (let
    (
      (report (unwrap! (map-get? snow-reports report-id) err-not-found))
    )
    (asserts! (is-eq tx-sender (var-get oracle-admin)) err-owner-only)
    
    (map-set snow-reports report-id
      (merge report { is-verified: true })
    )
    
    (update-source-stats (get source-type report) true)
    (update-reporter-reputation (get reporter report) true)
    
    (ok true)
  )
)

(define-public (set-location-alert
  (location (string-ascii 200))
  (alert-level uint)
  (threshold-exceeded bool)
)
  (begin
    (asserts! (is-eq tx-sender (var-get oracle-admin)) err-owner-only)
    
    (map-set location-alerts location
      {
        alert-level: alert-level,
        threshold-exceeded: threshold-exceeded,
        last-alert: stacks-block-height
      }
    )
    
    (ok true)
  )
)

(define-public (add-authorized-reporter (reporter principal))
  (let
    (
      (current-list (var-get authorized-reporters))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-none (index-of current-list reporter)) err-source-exists)
    
    (var-set authorized-reporters (unwrap! (as-max-len? (append current-list reporter) u100) err-source-exists))
    
    (ok true)
  )
)

(define-public (set-oracle-admin (new-admin principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set oracle-admin new-admin)
    (ok true)
  )
)

;; read only functions
(define-read-only (get-snow-report (report-id uint))
  (ok (map-get? snow-reports report-id))
)

(define-read-only (get-location-data (location (string-ascii 200)))
  (ok (map-get? location-accumulation location))
)

(define-read-only (get-location-alert (location (string-ascii 200)))
  (ok (map-get? location-alerts location))
)

(define-read-only (get-source-stats (source-type uint))
  (ok (map-get? source-statistics { source-type: source-type }))
)

(define-read-only (get-reporter-reputation (reporter principal))
  (ok (map-get? reporter-reputation reporter))
)

(define-read-only (is-reporter-authorized (reporter principal))
  (ok (is-authorized-reporter reporter))
)

(define-read-only (get-total-reports)
  (ok (var-get total-reports))
)

(define-read-only (get-oracle-admin)
  (ok (var-get oracle-admin))
)

(define-read-only (check-data-freshness (location (string-ascii 200)))
  (match (map-get? location-accumulation location)
    data (ok (is-data-fresh (get last-updated data)))
    (ok false)
  )
)

