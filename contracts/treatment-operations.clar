;; Treatment Operations Contract
;; Manages treatment facility operations and chemical dosing protocols

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-INVALID-PARAMETER (err u201))
(define-constant ERR-FACILITY-NOT-FOUND (err u202))
(define-constant ERR-INVALID-DOSAGE (err u203))
(define-constant ERR-EQUIPMENT-OFFLINE (err u204))

;; Data Variables
(define-data-var next-facility-id uint u1)
(define-data-var next-operation-id uint u1)
(define-data-var next-maintenance-id uint u1)

;; Data Maps
(define-map treatment-facilities
  { facility-id: uint }
  {
    name: (string-ascii 100),
    location: (string-ascii 200),
    capacity: uint,
    operator: principal,
    operational: bool,
    commissioned-date: uint
  }
)

(define-map chemical-dosing-protocols
  { protocol-id: uint }
  {
    facility-id: uint,
    chemical-type: (string-ascii 50),
    target-concentration: uint,
    max-dosage: uint,
    min-dosage: uint,
    active: bool
  }
)

(define-map treatment-operations
  { operation-id: uint }
  {
    facility-id: uint,
    timestamp: uint,
    flow-rate: uint,
    chlorine-dosage: uint,
    fluoride-dosage: uint,
    coagulant-dosage: uint,
    ph-adjustment: uint,
    operator: principal
  }
)

(define-map equipment-status
  { equipment-id: uint }
  {
    facility-id: uint,
    equipment-type: (string-ascii 50),
    status: (string-ascii 20),
    last-maintenance: uint,
    next-maintenance: uint,
    efficiency: uint
  }
)

(define-map maintenance-records
  { maintenance-id: uint }
  {
    equipment-id: uint,
    maintenance-type: (string-ascii 50),
    performed-by: principal,
    completion-date: uint,
    notes: (string-ascii 500),
    cost: uint
  }
)

(define-map facility-operators
  { operator: principal }
  { authorized: bool }
)

;; Authorization Functions
(define-public (authorize-facility-operator (operator principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (ok (map-set facility-operators { operator: operator } { authorized: true }))
  )
)

(define-public (revoke-facility-operator (operator principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (ok (map-set facility-operators { operator: operator } { authorized: false }))
  )
)

;; Facility Management Functions
(define-public (register-treatment-facility
  (name (string-ascii 100))
  (location (string-ascii 200))
  (capacity uint))
  (let ((facility-id (var-get next-facility-id)))
    (begin
      (asserts! (is-authorized-facility-operator tx-sender) ERR-NOT-AUTHORIZED)
      (asserts! (> (len name) u0) ERR-INVALID-PARAMETER)
      (asserts! (> capacity u0) ERR-INVALID-PARAMETER)
      (map-set treatment-facilities
        { facility-id: facility-id }
        {
          name: name,
          location: location,
          capacity: capacity,
          operator: tx-sender,
          operational: true,
          commissioned-date: block-height
        }
      )
      (var-set next-facility-id (+ facility-id u1))
      (ok facility-id)
    )
  )
)

(define-public (update-facility-status (facility-id uint) (operational bool))
  (let ((facility (unwrap! (map-get? treatment-facilities { facility-id: facility-id }) ERR-FACILITY-NOT-FOUND)))
    (begin
      (asserts! (or (is-eq tx-sender CONTRACT-OWNER) (is-eq tx-sender (get operator facility))) ERR-NOT-AUTHORIZED)
      (ok (map-set treatment-facilities
        { facility-id: facility-id }
        (merge facility { operational: operational })
      ))
    )
  )
)

;; Chemical Dosing Protocol Management
(define-public (create-dosing-protocol
  (facility-id uint)
  (chemical-type (string-ascii 50))
  (target-concentration uint)
  (max-dosage uint)
  (min-dosage uint))
  (let ((protocol-id (var-get next-operation-id)))
    (begin
      (asserts! (is-authorized-facility-operator tx-sender) ERR-NOT-AUTHORIZED)
      (asserts! (is-some (map-get? treatment-facilities { facility-id: facility-id })) ERR-FACILITY-NOT-FOUND)
      (asserts! (< min-dosage max-dosage) ERR-INVALID-PARAMETER)
      (asserts! (> target-concentration u0) ERR-INVALID-PARAMETER)
      (map-set chemical-dosing-protocols
        { protocol-id: protocol-id }
        {
          facility-id: facility-id,
          chemical-type: chemical-type,
          target-concentration: target-concentration,
          max-dosage: max-dosage,
          min-dosage: min-dosage,
          active: true
        }
      )
      (ok protocol-id)
    )
  )
)

;; Treatment Operations Recording
(define-public (record-treatment-operation
  (facility-id uint)
  (flow-rate uint)
  (chlorine-dosage uint)
  (fluoride-dosage uint)
  (coagulant-dosage uint)
  (ph-adjustment uint))
  (let
    ((operation-id (var-get next-operation-id))
     (facility (unwrap! (map-get? treatment-facilities { facility-id: facility-id }) ERR-FACILITY-NOT-FOUND)))
    (begin
      (asserts! (is-authorized-facility-operator tx-sender) ERR-NOT-AUTHORIZED)
      (asserts! (get operational facility) ERR-EQUIPMENT-OFFLINE)
      (asserts! (<= flow-rate (get capacity facility)) ERR-INVALID-PARAMETER)
      (asserts! (validate-chemical-dosages facility-id chlorine-dosage fluoride-dosage coagulant-dosage) ERR-INVALID-DOSAGE)

      (map-set treatment-operations
        { operation-id: operation-id }
        {
          facility-id: facility-id,
          timestamp: block-height,
          flow-rate: flow-rate,
          chlorine-dosage: chlorine-dosage,
          fluoride-dosage: fluoride-dosage,
          coagulant-dosage: coagulant-dosage,
          ph-adjustment: ph-adjustment,
          operator: tx-sender
        }
      )

      (var-set next-operation-id (+ operation-id u1))
      (ok operation-id)
    )
  )
)

;; Equipment Management
(define-public (register-equipment
  (facility-id uint)
  (equipment-type (string-ascii 50))
  (efficiency uint))
  (let ((equipment-id (var-get next-maintenance-id)))
    (begin
      (asserts! (is-authorized-facility-operator tx-sender) ERR-NOT-AUTHORIZED)
      (asserts! (is-some (map-get? treatment-facilities { facility-id: facility-id })) ERR-FACILITY-NOT-FOUND)
      (asserts! (<= efficiency u100) ERR-INVALID-PARAMETER)
      (map-set equipment-status
        { equipment-id: equipment-id }
        {
          facility-id: facility-id,
          equipment-type: equipment-type,
          status: "OPERATIONAL",
          last-maintenance: block-height,
          next-maintenance: (+ block-height u8760), ;; Approximately 1 year
          efficiency: efficiency
        }
      )
      (var-set next-maintenance-id (+ equipment-id u1))
      (ok equipment-id)
    )
  )
)

(define-public (update-equipment-status
  (equipment-id uint)
  (status (string-ascii 20))
  (efficiency uint))
  (let ((equipment (unwrap! (map-get? equipment-status { equipment-id: equipment-id }) ERR-FACILITY-NOT-FOUND)))
    (begin
      (asserts! (is-authorized-facility-operator tx-sender) ERR-NOT-AUTHORIZED)
      (asserts! (<= efficiency u100) ERR-INVALID-PARAMETER)
      (ok (map-set equipment-status
        { equipment-id: equipment-id }
        (merge equipment {
          status: status,
          efficiency: efficiency
        })
      ))
    )
  )
)

;; Maintenance Management
(define-public (record-maintenance
  (equipment-id uint)
  (maintenance-type (string-ascii 50))
  (notes (string-ascii 500))
  (cost uint))
  (let
    ((maintenance-id (var-get next-maintenance-id))
     (equipment (unwrap! (map-get? equipment-status { equipment-id: equipment-id }) ERR-FACILITY-NOT-FOUND)))
    (begin
      (asserts! (is-authorized-facility-operator tx-sender) ERR-NOT-AUTHORIZED)
      (map-set maintenance-records
        { maintenance-id: maintenance-id }
        {
          equipment-id: equipment-id,
          maintenance-type: maintenance-type,
          performed-by: tx-sender,
          completion-date: block-height,
          notes: notes,
          cost: cost
        }
      )

      ;; Update equipment last maintenance date
      (map-set equipment-status
        { equipment-id: equipment-id }
        (merge equipment {
          last-maintenance: block-height,
          next-maintenance: (+ block-height u8760)
        })
      )

      (var-set next-maintenance-id (+ maintenance-id u1))
      (ok maintenance-id)
    )
  )
)

;; Validation Functions
(define-private (validate-chemical-dosages
  (facility-id uint)
  (chlorine-dosage uint)
  (fluoride-dosage uint)
  (coagulant-dosage uint))
  (and
    (<= chlorine-dosage u500)  ;; Max 5.0 mg/L
    (<= fluoride-dosage u150)  ;; Max 1.5 mg/L
    (<= coagulant-dosage u1000) ;; Max 10.0 mg/L
  )
)

;; Query Functions
(define-read-only (get-facility-info (facility-id uint))
  (map-get? treatment-facilities { facility-id: facility-id })
)

(define-read-only (get-operation-info (operation-id uint))
  (map-get? treatment-operations { operation-id: operation-id })
)

(define-read-only (get-equipment-info (equipment-id uint))
  (map-get? equipment-status { equipment-id: equipment-id })
)

(define-read-only (get-maintenance-record (maintenance-id uint))
  (map-get? maintenance-records { maintenance-id: maintenance-id })
)

(define-read-only (get-dosing-protocol (protocol-id uint))
  (map-get? chemical-dosing-protocols { protocol-id: protocol-id })
)

(define-read-only (is-authorized-facility-operator (operator principal))
  (default-to false (get authorized (map-get? facility-operators { operator: operator })))
)

;; Utility Functions
(define-read-only (get-next-facility-id)
  (var-get next-facility-id)
)

(define-read-only (get-next-operation-id)
  (var-get next-operation-id)
)
