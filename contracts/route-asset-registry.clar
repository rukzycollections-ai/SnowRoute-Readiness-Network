;; title: route-asset-registry
;; version: 1.0.0
;; summary: Register and manage streets, priority corridors, hospitals, and school zones
;; description: Foundational contract for maintaining comprehensive inventory of infrastructure assets requiring snow removal services

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-priority (err u103))
(define-constant err-unauthorized (err u104))

;; Priority levels: 1 = Critical (Hospitals), 2 = High (School zones), 3 = Medium (Main roads), 4 = Low (Residential)
(define-constant priority-critical u1)
(define-constant priority-high u2)
(define-constant priority-medium u3)
(define-constant priority-low u4)

;; Asset types
(define-constant asset-type-street u1)
(define-constant asset-type-corridor u2)
(define-constant asset-type-hospital u3)
(define-constant asset-type-school-zone u4)

;; data vars
(define-data-var asset-id-nonce uint u0)
(define-data-var total-assets uint u0)
(define-data-var authorized-registrars (list 50 principal) (list))

;; data maps
(define-map assets
  uint
  {
    name: (string-ascii 100),
    asset-type: uint,
    priority: uint,
    location: (string-ascii 200),
    length-meters: uint,
    width-meters: uint,
    registered-by: principal,
    registered-at: uint,
    last-updated: uint,
    is-active: bool
  }
)

(define-map asset-metadata
  uint
  {
    surface-type: (string-ascii 50),
    slope-grade: uint,
    traffic-volume: uint,
    special-notes: (string-ascii 300)
  }
)

(define-map priority-index
  { priority: uint }
  { asset-count: uint }
)

(define-map type-index
  { asset-type: uint }
  { asset-count: uint }
)

(define-map registrar-assets
  { registrar: principal }
  { registered-count: uint }
)

;; private functions
(define-private (is-authorized (caller principal))
  (or 
    (is-eq caller contract-owner)
    (is-some (index-of (var-get authorized-registrars) caller))
  )
)

(define-private (is-valid-priority (priority uint))
  (and (>= priority priority-critical) (<= priority priority-low))
)

(define-private (is-valid-asset-type (asset-type uint))
  (and (>= asset-type asset-type-street) (<= asset-type asset-type-school-zone))
)

(define-private (increment-priority-count (priority uint))
  (let
    (
      (current-count (default-to u0 (get asset-count (map-get? priority-index { priority: priority }))))
    )
    (map-set priority-index 
      { priority: priority }
      { asset-count: (+ current-count u1) }
    )
  )
)

(define-private (increment-type-count (asset-type uint))
  (let
    (
      (current-count (default-to u0 (get asset-count (map-get? type-index { asset-type: asset-type }))))
    )
    (map-set type-index 
      { asset-type: asset-type }
      { asset-count: (+ current-count u1) }
    )
  )
)

(define-private (increment-registrar-count (registrar principal))
  (let
    (
      (current-count (default-to u0 (get registered-count (map-get? registrar-assets { registrar: registrar }))))
    )
    (map-set registrar-assets
      { registrar: registrar }
      { registered-count: (+ current-count u1) }
    )
  )
)

;; public functions
(define-public (register-asset 
  (name (string-ascii 100))
  (asset-type uint)
  (priority uint)
  (location (string-ascii 200))
  (length-meters uint)
  (width-meters uint)
)
  (let
    (
      (new-asset-id (+ (var-get asset-id-nonce) u1))
      (caller tx-sender)
    )
    (asserts! (is-authorized caller) err-unauthorized)
    (asserts! (is-valid-priority priority) err-invalid-priority)
    (asserts! (is-valid-asset-type asset-type) err-invalid-priority)
    
    (map-set assets new-asset-id
      {
        name: name,
        asset-type: asset-type,
        priority: priority,
        location: location,
        length-meters: length-meters,
        width-meters: width-meters,
        registered-by: caller,
        registered-at: stacks-block-height,
        last-updated: stacks-block-height,
        is-active: true
      }
    )
    
    (var-set asset-id-nonce new-asset-id)
    (var-set total-assets (+ (var-get total-assets) u1))
    (increment-priority-count priority)
    (increment-type-count asset-type)
    (increment-registrar-count caller)
    
    (ok new-asset-id)
  )
)

(define-public (update-asset-metadata
  (asset-id uint)
  (surface-type (string-ascii 50))
  (slope-grade uint)
  (traffic-volume uint)
  (special-notes (string-ascii 300))
)
  (let
    (
      (asset (unwrap! (map-get? assets asset-id) err-not-found))
    )
    (asserts! (is-authorized tx-sender) err-unauthorized)
    
    (map-set asset-metadata asset-id
      {
        surface-type: surface-type,
        slope-grade: slope-grade,
        traffic-volume: traffic-volume,
        special-notes: special-notes
      }
    )
    
    (ok true)
  )
)

(define-public (update-asset-priority (asset-id uint) (new-priority uint))
  (let
    (
      (asset (unwrap! (map-get? assets asset-id) err-not-found))
    )
    (asserts! (is-authorized tx-sender) err-unauthorized)
    (asserts! (is-valid-priority new-priority) err-invalid-priority)
    
    (map-set assets asset-id
      (merge asset { priority: new-priority, last-updated: stacks-block-height })
    )
    
    (ok true)
  )
)

(define-public (deactivate-asset (asset-id uint))
  (let
    (
      (asset (unwrap! (map-get? assets asset-id) err-not-found))
    )
    (asserts! (is-authorized tx-sender) err-unauthorized)
    
    (map-set assets asset-id
      (merge asset { is-active: false, last-updated: stacks-block-height })
    )
    
    (ok true)
  )
)

(define-public (add-authorized-registrar (registrar principal))
  (let
    (
      (current-list (var-get authorized-registrars))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-none (index-of current-list registrar)) err-already-exists)
    
    (var-set authorized-registrars (unwrap! (as-max-len? (append current-list registrar) u50) err-already-exists))
    
    (ok true)
  )
)

(define-public (remove-authorized-registrar (registrar principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set authorized-registrars 
      (filter check-not-registrar (var-get authorized-registrars))
    )
    (ok true)
  )
)

(define-private (check-not-registrar (principal-to-check principal))
  (not (is-eq principal-to-check tx-sender))
)

;; read only functions
(define-read-only (get-asset (asset-id uint))
  (ok (map-get? assets asset-id))
)

(define-read-only (get-asset-metadata (asset-id uint))
  (ok (map-get? asset-metadata asset-id))
)

(define-read-only (get-total-assets)
  (ok (var-get total-assets))
)

(define-read-only (get-assets-by-priority (priority uint))
  (ok (map-get? priority-index { priority: priority }))
)

(define-read-only (get-assets-by-type (asset-type uint))
  (ok (map-get? type-index { asset-type: asset-type }))
)

(define-read-only (get-registrar-stats (registrar principal))
  (ok (map-get? registrar-assets { registrar: registrar }))
)

(define-read-only (is-registrar-authorized (registrar principal))
  (ok (is-authorized registrar))
)

(define-read-only (get-contract-owner)
  (ok contract-owner)
)

