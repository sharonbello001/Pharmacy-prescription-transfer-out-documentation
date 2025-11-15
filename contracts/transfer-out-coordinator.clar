;; Transfer Out Coordinator Contract
;; Manages prescription transfer documentation, pharmacy verification, and compliance tracking

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-input (err u104))
(define-constant err-not-verified (err u105))
(define-constant err-invalid-status (err u106))

;; Data Variables
(define-data-var transfer-nonce uint u0)
(define-data-var communication-nonce uint u0)
(define-data-var pharmacy-nonce uint u0)

;; Data Maps

;; Pharmacy Registry
(define-map pharmacies
  { pharmacy-id: uint }
  {
    pharmacy-principal: principal,
    pharmacy-name: (string-ascii 200),
    license-number: (string-ascii 50),
    dea-number: (string-ascii 20),
    state: (string-ascii 2),
    phone: (string-ascii 20),
    is-verified: bool,
    verification-date: uint,
    is-active: bool
  }
)

;; Reverse lookup for pharmacy principal to ID
(define-map pharmacy-lookup
  { pharmacy-principal: principal }
  { pharmacy-id: uint }
)

;; Prescription Transfer Records
(define-map transfer-records
  { transfer-id: uint }
  {
    sending-pharmacy-id: uint,
    receiving-pharmacy-id: uint,
    patient-identifier: (string-ascii 100),
    medication-name: (string-ascii 200),
    ndc-code: (string-ascii 20),
    strength: (string-ascii 50),
    quantity-transferred: uint,
    refills-remaining: uint,
    original-rx-number: (string-ascii 50),
    prescriber-name: (string-ascii 200),
    prescriber-dea: (string-ascii 20),
    is-controlled-substance: bool,
    controlled-schedule: (optional (string-ascii 10)),
    transfer-reason: (string-ascii 300),
    initiated-by: principal,
    initiated-date: uint,
    transfer-status: (string-ascii 20),
    confirmed-date: (optional uint),
    confirmed-by: (optional principal)
  }
)

;; Communication Logs
(define-map communications
  { communication-id: uint }
  {
    transfer-id: uint,
    from-pharmacy-id: uint,
    to-pharmacy-id: uint,
    message-type: (string-ascii 50),
    message-content: (string-ascii 500),
    sent-by: principal,
    sent-date: uint,
    requires-response: bool,
    response-received: bool
  }
)

;; Transfer Verifications
(define-map transfer-verifications
  { transfer-id: uint }
  {
    dea-verified: bool,
    license-verified: bool,
    controlled-substance-check: bool,
    state-compliance-check: bool,
    pharmacist-verified: bool,
    verification-date: uint,
    verified-by: principal,
    verification-notes: (optional (string-ascii 300))
  }
)

;; Pharmacy Statistics
(define-map pharmacy-stats
  { pharmacy-id: uint }
  {
    total-transfers-out: uint,
    total-transfers-in: uint,
    pending-transfers: uint,
    confirmed-transfers: uint,
    failed-transfers: uint,
    last-transfer-date: uint
  }
)

;; Authorized Pharmacists
(define-map authorized-pharmacists
  { pharmacist: principal }
  {
    pharmacy-id: uint,
    license-number: (string-ascii 50),
    is-authorized: bool,
    authorization-date: uint
  }
)

;; Read-Only Functions

(define-read-only (get-pharmacy (pharmacy-id uint))
  (map-get? pharmacies { pharmacy-id: pharmacy-id })
)

(define-read-only (get-pharmacy-by-principal (pharmacy-principal principal))
  (match (map-get? pharmacy-lookup { pharmacy-principal: pharmacy-principal })
    lookup (map-get? pharmacies { pharmacy-id: (get pharmacy-id lookup) })
    none
  )
)

(define-read-only (get-transfer-record (transfer-id uint))
  (map-get? transfer-records { transfer-id: transfer-id })
)

(define-read-only (get-communication (communication-id uint))
  (map-get? communications { communication-id: communication-id })
)

(define-read-only (get-transfer-verification (transfer-id uint))
  (map-get? transfer-verifications { transfer-id: transfer-id })
)

(define-read-only (get-pharmacy-stats (pharmacy-id uint))
  (map-get? pharmacy-stats { pharmacy-id: pharmacy-id })
)

(define-read-only (is-authorized-pharmacist (pharmacist principal))
  (match (map-get? authorized-pharmacists { pharmacist: pharmacist })
    auth (get is-authorized auth)
    false
  )
)

(define-read-only (get-pharmacist-info (pharmacist principal))
  (map-get? authorized-pharmacists { pharmacist: pharmacist })
)

(define-read-only (get-current-transfer-nonce)
  (var-get transfer-nonce)
)

(define-read-only (get-current-communication-nonce)
  (var-get communication-nonce)
)

(define-read-only (get-current-pharmacy-nonce)
  (var-get pharmacy-nonce)
)

;; Public Functions

;; Register a pharmacy
(define-public (register-pharmacy
    (pharmacy-principal principal)
    (pharmacy-name (string-ascii 200))
    (license-number (string-ascii 50))
    (dea-number (string-ascii 20))
    (state (string-ascii 2))
    (phone (string-ascii 20)))
  (let
    (
      (pharmacy-id (+ (var-get pharmacy-nonce) u1))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-none (map-get? pharmacy-lookup { pharmacy-principal: pharmacy-principal })) err-already-exists)
    
    (map-set pharmacies
      { pharmacy-id: pharmacy-id }
      {
        pharmacy-principal: pharmacy-principal,
        pharmacy-name: pharmacy-name,
        license-number: license-number,
        dea-number: dea-number,
        state: state,
        phone: phone,
        is-verified: false,
        verification-date: u0,
        is-active: true
      }
    )
    
    (map-set pharmacy-lookup
      { pharmacy-principal: pharmacy-principal }
      { pharmacy-id: pharmacy-id }
    )
    
    (map-set pharmacy-stats
      { pharmacy-id: pharmacy-id }
      {
        total-transfers-out: u0,
        total-transfers-in: u0,
        pending-transfers: u0,
        confirmed-transfers: u0,
        failed-transfers: u0,
        last-transfer-date: u0
      }
    )
    
    (var-set pharmacy-nonce pharmacy-id)
    (ok pharmacy-id)
  )
)

;; Verify pharmacy credentials
(define-public (verify-pharmacy (pharmacy-id uint))
  (let
    (
      (pharmacy (unwrap! (map-get? pharmacies { pharmacy-id: pharmacy-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set pharmacies
      { pharmacy-id: pharmacy-id }
      (merge pharmacy {
        is-verified: true,
        verification-date: block-height
      })
    )
    (ok true)
  )
)

;; Authorize pharmacist
(define-public (authorize-pharmacist
    (pharmacist principal)
    (pharmacy-id uint)
    (license-number (string-ascii 50)))
  (let
    (
      (pharmacy (unwrap! (map-get? pharmacies { pharmacy-id: pharmacy-id }) err-not-found))
    )
    (asserts! (or (is-eq tx-sender contract-owner) (is-eq tx-sender (get pharmacy-principal pharmacy))) err-unauthorized)
    (asserts! (get is-verified pharmacy) err-not-verified)
    
    (map-set authorized-pharmacists
      { pharmacist: pharmacist }
      {
        pharmacy-id: pharmacy-id,
        license-number: license-number,
        is-authorized: true,
        authorization-date: block-height
      }
    )
    (ok true)
  )
)

;; Initiate prescription transfer
(define-public (initiate-transfer
    (receiving-pharmacy-id uint)
    (patient-identifier (string-ascii 100))
    (medication-name (string-ascii 200))
    (ndc-code (string-ascii 20))
    (strength (string-ascii 50))
    (quantity-transferred uint)
    (refills-remaining uint)
    (original-rx-number (string-ascii 50))
    (prescriber-name (string-ascii 200))
    (prescriber-dea (string-ascii 20))
    (is-controlled-substance bool)
    (controlled-schedule (optional (string-ascii 10)))
    (transfer-reason (string-ascii 300)))
  (let
    (
      (transfer-id (+ (var-get transfer-nonce) u1))
      (pharmacist-info (unwrap! (map-get? authorized-pharmacists { pharmacist: tx-sender }) err-unauthorized))
      (sending-pharmacy-id (get pharmacy-id pharmacist-info))
      (sending-pharmacy (unwrap! (map-get? pharmacies { pharmacy-id: sending-pharmacy-id }) err-not-found))
      (receiving-pharmacy (unwrap! (map-get? pharmacies { pharmacy-id: receiving-pharmacy-id }) err-not-found))
    )
    (asserts! (get is-authorized pharmacist-info) err-unauthorized)
    (asserts! (get is-verified sending-pharmacy) err-not-verified)
    (asserts! (get is-verified receiving-pharmacy) err-not-verified)
    (asserts! (get is-active receiving-pharmacy) err-invalid-status)
    (asserts! (> quantity-transferred u0) err-invalid-input)
    
    (map-set transfer-records
      { transfer-id: transfer-id }
      {
        sending-pharmacy-id: sending-pharmacy-id,
        receiving-pharmacy-id: receiving-pharmacy-id,
        patient-identifier: patient-identifier,
        medication-name: medication-name,
        ndc-code: ndc-code,
        strength: strength,
        quantity-transferred: quantity-transferred,
        refills-remaining: refills-remaining,
        original-rx-number: original-rx-number,
        prescriber-name: prescriber-name,
        prescriber-dea: prescriber-dea,
        is-controlled-substance: is-controlled-substance,
        controlled-schedule: controlled-schedule,
        transfer-reason: transfer-reason,
        initiated-by: tx-sender,
        initiated-date: block-height,
        transfer-status: "pending",
        confirmed-date: none,
        confirmed-by: none
      }
    )
    
    (var-set transfer-nonce transfer-id)
    
    ;; Update sending pharmacy stats
    (match (map-get? pharmacy-stats { pharmacy-id: sending-pharmacy-id })
      stats (map-set pharmacy-stats
              { pharmacy-id: sending-pharmacy-id }
              (merge stats {
                total-transfers-out: (+ (get total-transfers-out stats) u1),
                pending-transfers: (+ (get pending-transfers stats) u1),
                last-transfer-date: block-height
              }))
      true
    )
    
    ;; Update receiving pharmacy stats
    (match (map-get? pharmacy-stats { pharmacy-id: receiving-pharmacy-id })
      stats (map-set pharmacy-stats
              { pharmacy-id: receiving-pharmacy-id }
              (merge stats {
                total-transfers-in: (+ (get total-transfers-in stats) u1),
                pending-transfers: (+ (get pending-transfers stats) u1)
              }))
      true
    )
    
    (ok transfer-id)
  )
)

;; Create transfer verification
(define-public (create-transfer-verification
    (transfer-id uint)
    (dea-verified bool)
    (license-verified bool)
    (controlled-substance-check bool)
    (state-compliance-check bool)
    (pharmacist-verified bool)
    (verification-notes (optional (string-ascii 300))))
  (let
    (
      (transfer (unwrap! (map-get? transfer-records { transfer-id: transfer-id }) err-not-found))
      (pharmacist-info (unwrap! (map-get? authorized-pharmacists { pharmacist: tx-sender }) err-unauthorized))
    )
    (asserts! (get is-authorized pharmacist-info) err-unauthorized)
    (asserts! (or (is-eq (get pharmacy-id pharmacist-info) (get sending-pharmacy-id transfer))
                  (is-eq (get pharmacy-id pharmacist-info) (get receiving-pharmacy-id transfer))) err-unauthorized)
    
    (map-set transfer-verifications
      { transfer-id: transfer-id }
      {
        dea-verified: dea-verified,
        license-verified: license-verified,
        controlled-substance-check: controlled-substance-check,
        state-compliance-check: state-compliance-check,
        pharmacist-verified: pharmacist-verified,
        verification-date: block-height,
        verified-by: tx-sender,
        verification-notes: verification-notes
      }
    )
    (ok true)
  )
)

;; Log communication between pharmacies
(define-public (log-communication
    (transfer-id uint)
    (message-type (string-ascii 50))
    (message-content (string-ascii 500))
    (requires-response bool))
  (let
    (
      (communication-id (+ (var-get communication-nonce) u1))
      (transfer (unwrap! (map-get? transfer-records { transfer-id: transfer-id }) err-not-found))
      (pharmacist-info (unwrap! (map-get? authorized-pharmacists { pharmacist: tx-sender }) err-unauthorized))
      (from-pharmacy-id (get pharmacy-id pharmacist-info))
      (to-pharmacy-id (if (is-eq from-pharmacy-id (get sending-pharmacy-id transfer))
                          (get receiving-pharmacy-id transfer)
                          (get sending-pharmacy-id transfer)))
    )
    (asserts! (get is-authorized pharmacist-info) err-unauthorized)
    (asserts! (or (is-eq from-pharmacy-id (get sending-pharmacy-id transfer))
                  (is-eq from-pharmacy-id (get receiving-pharmacy-id transfer))) err-unauthorized)
    
    (map-set communications
      { communication-id: communication-id }
      {
        transfer-id: transfer-id,
        from-pharmacy-id: from-pharmacy-id,
        to-pharmacy-id: to-pharmacy-id,
        message-type: message-type,
        message-content: message-content,
        sent-by: tx-sender,
        sent-date: block-height,
        requires-response: requires-response,
        response-received: false
      }
    )
    
    (var-set communication-nonce communication-id)
    (ok communication-id)
  )
)

;; Mark communication response received
(define-public (mark-response-received (communication-id uint))
  (let
    (
      (communication (unwrap! (map-get? communications { communication-id: communication-id }) err-not-found))
      (pharmacist-info (unwrap! (map-get? authorized-pharmacists { pharmacist: tx-sender }) err-unauthorized))
    )
    (asserts! (get is-authorized pharmacist-info) err-unauthorized)
    (asserts! (is-eq (get pharmacy-id pharmacist-info) (get to-pharmacy-id communication)) err-unauthorized)
    
    (map-set communications
      { communication-id: communication-id }
      (merge communication { response-received: true })
    )
    (ok true)
  )
)

;; Confirm transfer receipt
(define-public (confirm-transfer (transfer-id uint))
  (let
    (
      (transfer (unwrap! (map-get? transfer-records { transfer-id: transfer-id }) err-not-found))
      (pharmacist-info (unwrap! (map-get? authorized-pharmacists { pharmacist: tx-sender }) err-unauthorized))
    )
    (asserts! (get is-authorized pharmacist-info) err-unauthorized)
    (asserts! (is-eq (get pharmacy-id pharmacist-info) (get receiving-pharmacy-id transfer)) err-unauthorized)
    (asserts! (is-eq (get transfer-status transfer) "pending") err-invalid-status)
    
    (map-set transfer-records
      { transfer-id: transfer-id }
      (merge transfer {
        transfer-status: "confirmed",
        confirmed-date: (some block-height),
        confirmed-by: (some tx-sender)
      })
    )
    
    ;; Update pharmacy stats
    (match (map-get? pharmacy-stats { pharmacy-id: (get sending-pharmacy-id transfer) })
      stats (map-set pharmacy-stats
              { pharmacy-id: (get sending-pharmacy-id transfer) }
              (merge stats {
                pending-transfers: (if (> (get pending-transfers stats) u0)
                                      (- (get pending-transfers stats) u1)
                                      u0),
                confirmed-transfers: (+ (get confirmed-transfers stats) u1)
              }))
      true
    )
    
    (match (map-get? pharmacy-stats { pharmacy-id: (get receiving-pharmacy-id transfer) })
      stats (map-set pharmacy-stats
              { pharmacy-id: (get receiving-pharmacy-id transfer) }
              (merge stats {
                pending-transfers: (if (> (get pending-transfers stats) u0)
                                      (- (get pending-transfers stats) u1)
                                      u0),
                confirmed-transfers: (+ (get confirmed-transfers stats) u1)
              }))
      true
    )
    
    (ok true)
  )
)

;; Cancel/reject transfer
(define-public (cancel-transfer (transfer-id uint) (reason (string-ascii 300)))
  (let
    (
      (transfer (unwrap! (map-get? transfer-records { transfer-id: transfer-id }) err-not-found))
      (pharmacist-info (unwrap! (map-get? authorized-pharmacists { pharmacist: tx-sender }) err-unauthorized))
    )
    (asserts! (get is-authorized pharmacist-info) err-unauthorized)
    (asserts! (or (is-eq (get pharmacy-id pharmacist-info) (get sending-pharmacy-id transfer))
                  (is-eq (get pharmacy-id pharmacist-info) (get receiving-pharmacy-id transfer))) err-unauthorized)
    (asserts! (is-eq (get transfer-status transfer) "pending") err-invalid-status)
    
    (map-set transfer-records
      { transfer-id: transfer-id }
      (merge transfer { transfer-status: "cancelled" })
    )
    
    ;; Log cancellation as communication
    (try! (log-communication transfer-id "cancellation" reason false))
    
    ;; Update pharmacy stats
    (match (map-get? pharmacy-stats { pharmacy-id: (get sending-pharmacy-id transfer) })
      stats (map-set pharmacy-stats
              { pharmacy-id: (get sending-pharmacy-id transfer) }
              (merge stats {
                pending-transfers: (if (> (get pending-transfers stats) u0)
                                      (- (get pending-transfers stats) u1)
                                      u0),
                failed-transfers: (+ (get failed-transfers stats) u1)
              }))
      true
    )
    
    (match (map-get? pharmacy-stats { pharmacy-id: (get receiving-pharmacy-id transfer) })
      stats (map-set pharmacy-stats
              { pharmacy-id: (get receiving-pharmacy-id transfer) }
              (merge stats {
                pending-transfers: (if (> (get pending-transfers stats) u0)
                                      (- (get pending-transfers stats) u1)
                                      u0),
                failed-transfers: (+ (get failed-transfers stats) u1)
              }))
      true
    )
    
    (ok true)
  )
)

;; Deactivate pharmacy
(define-public (deactivate-pharmacy (pharmacy-id uint))
  (let
    (
      (pharmacy (unwrap! (map-get? pharmacies { pharmacy-id: pharmacy-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set pharmacies
      { pharmacy-id: pharmacy-id }
      (merge pharmacy { is-active: false })
    )
    (ok true)
  )
)

;; Revoke pharmacist authorization
(define-public (revoke-pharmacist (pharmacist principal))
  (let
    (
      (pharmacist-info (unwrap! (map-get? authorized-pharmacists { pharmacist: pharmacist }) err-not-found))
      (pharmacy (unwrap! (map-get? pharmacies { pharmacy-id: (get pharmacy-id pharmacist-info) }) err-not-found))
    )
    (asserts! (or (is-eq tx-sender contract-owner) (is-eq tx-sender (get pharmacy-principal pharmacy))) err-unauthorized)
    
    (map-set authorized-pharmacists
      { pharmacist: pharmacist }
      (merge pharmacist-info { is-authorized: false })
    )
    (ok true)
  )
)


;; title: transfer-out-coordinator
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

