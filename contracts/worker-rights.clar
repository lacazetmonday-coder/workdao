;; Worker Rights Smart Contract
;; A comprehensive blockchain-based worker rights protection and dispute resolution system

;; Error codes
(define-constant ERR-UNAUTHORIZED (err u200))
(define-constant ERR-WORKER-NOT-FOUND (err u201))
(define-constant ERR-WORKER-ALREADY-EXISTS (err u202))
(define-constant ERR-VIOLATION-NOT-FOUND (err u203))
(define-constant ERR-DISPUTE-NOT-FOUND (err u204))
(define-constant ERR-INVALID-STATUS (err u205))
(define-constant ERR-INVALID-SEVERITY (err u206))
(define-constant ERR-WORKER-INACTIVE (err u207))
(define-constant ERR-DISPUTE-ALREADY-RESOLVED (err u208))
(define-constant ERR-INSUFFICIENT-REPUTATION (err u209))
(define-constant ERR-INVALID-VIOLATION-TYPE (err u210))
(define-constant ERR-SYSTEM-NOT-INITIALIZED (err u211))

;; Contract owner and system admin
(define-data-var system-admin principal tx-sender)
(define-data-var system-initialized bool false)

;; Counters for unique IDs
(define-data-var worker-counter uint u0)
(define-data-var violation-counter uint u0)
(define-data-var dispute-counter uint u0)
(define-data-var benefit-counter uint u0)

;; System configuration
(define-data-var minimum-reputation-for-reporting uint u50)
(define-data-var dispute-resolution-period uint u2016) ;; ~14 days in blocks
(define-data-var max-violations-before-review uint u5)

;; Worker profile management
(define-map workers
  { worker-id: uint }
  {
    wallet-address: principal,
    name: (string-ascii 50),
    job-title: (string-ascii 50),
    department: (string-ascii 30),
    hire-date: uint,
    status: (string-ascii 20), ;; "active", "inactive", "suspended", "terminated"
    reputation-score: uint,
    violations-reported: uint,
    disputes-filed: uint,
    disputes-won: uint,
    total-benefits: uint
  }
)

;; Worker address to ID mapping
(define-map worker-addresses
  { address: principal }
  { worker-id: uint }
)

;; Rights violation reports
(define-map violation-reports
  { report-id: uint }
  {
    reporter: principal,
    reported-worker: (optional principal),
    violation-type: (string-ascii 50), ;; "harassment", "discrimination", "unsafe-conditions", "wage-theft", "overtime-violation"
    description: (string-ascii 300),
    severity: (string-ascii 10), ;; "low", "medium", "high", "critical"
    reported-date: uint,
    status: (string-ascii 20), ;; "open", "investigating", "resolved", "dismissed"
    investigator: (optional principal),
    resolution-notes: (string-ascii 200),
    resolution-date: (optional uint),
    is-anonymous: bool
  }
)

;; Formal dispute cases
(define-map disputes
  { dispute-id: uint }
  {
    complainant: principal,
    respondent: (optional principal),
    dispute-type: (string-ascii 50),
    description: (string-ascii 400),
    evidence-hash: (string-ascii 64), ;; IPFS hash or similar
    filed-date: uint,
    resolution-deadline: uint,
    status: (string-ascii 20), ;; "open", "mediation", "arbitration", "resolved", "dismissed"
    mediator: (optional principal),
    resolution: (string-ascii 300),
    resolution-date: (optional uint),
    compensation-amount: uint
  }
)

;; Worker benefits and compensation tracking
(define-map worker-benefits
  { benefit-id: uint }
  {
    worker-id: uint,
    benefit-type: (string-ascii 30), ;; "salary", "bonus", "insurance", "vacation", "sick-leave"
    amount: uint,
    description: (string-ascii 100),
    granted-date: uint,
    granted-by: principal,
    is-active: bool
  }
)

;; System statistics
(define-map system-stats
  { key: (string-ascii 20) }
  {
    total-workers: uint,
    active-workers: uint,
    total-violations: uint,
    resolved-violations: uint,
    total-disputes: uint,
    resolved-disputes: uint,
    total-benefits-granted: uint,
    last-updated: uint
  }
)

;; Initialize the worker rights system
(define-public (initialize-system (organization-name (string-ascii 100)))
  (begin
    (asserts! (is-eq tx-sender (var-get system-admin)) ERR-UNAUTHORIZED)
    (asserts! (not (var-get system-initialized)) ERR-WORKER-ALREADY-EXISTS)
    
    ;; Initialize system statistics
    (map-set system-stats
      { key: "main" }
      {
        total-workers: u0,
        active-workers: u0,
        total-violations: u0,
        resolved-violations: u0,
        total-disputes: u0,
        resolved-disputes: u0,
        total-benefits-granted: u0,
        last-updated: stacks-block-height
      }
    )
    
    ;; Mark system as initialized
    (var-set system-initialized true)
    
    (ok true)
  )
)

;; Register a new worker
(define-public (register-worker
  (name (string-ascii 50))
  (job-title (string-ascii 50))
  (department (string-ascii 30))
)
  (let (
    (worker-id (+ (var-get worker-counter) u1))
    (admin (var-get system-admin))
  )
    ;; Only admin can register workers initially
    (asserts! (is-eq tx-sender admin) ERR-UNAUTHORIZED)
    (asserts! (var-get system-initialized) ERR-SYSTEM-NOT-INITIALIZED)
    
    ;; Check if worker already exists
    (asserts! (is-none (map-get? worker-addresses { address: tx-sender })) ERR-WORKER-ALREADY-EXISTS)
    
    ;; Update worker counter
    (var-set worker-counter worker-id)
    
    ;; Create worker record
    (map-set workers
      { worker-id: worker-id }
      {
        wallet-address: tx-sender,
        name: name,
        job-title: job-title,
        department: department,
        hire-date: stacks-block-height,
        status: "active",
        reputation-score: u100, ;; Start with neutral reputation
        violations-reported: u0,
        disputes-filed: u0,
        disputes-won: u0,
        total-benefits: u0
      }
    )
    
    ;; Create address mapping
    (map-set worker-addresses
      { address: tx-sender }
      { worker-id: worker-id }
    )
    
    ;; Update system statistics
    (update-system-stats "worker-registered")
    
    (ok worker-id)
  )
)

;; Report a workplace violation
(define-public (report-violation
  (reported-worker (optional principal))
  (violation-type (string-ascii 50))
  (description (string-ascii 300))
  (severity (string-ascii 10))
  (is-anonymous bool)
)
  (let (
    (report-id (+ (var-get violation-counter) u1))
    (reporter-info (get-worker-by-address tx-sender))
  )
    ;; Verify reporter exists (unless anonymous)
    (asserts! (or is-anonymous (is-some reporter-info)) ERR-WORKER-NOT-FOUND)
    
    ;; Validate inputs
    (asserts! (is-valid-violation-type violation-type) ERR-INVALID-VIOLATION-TYPE)
    (asserts! (is-valid-severity severity) ERR-INVALID-SEVERITY)
    
    ;; Check reputation if not anonymous
    (if (not is-anonymous)
      (match reporter-info worker-data
        (asserts! (>= (get reputation-score worker-data) (var-get minimum-reputation-for-reporting)) ERR-INSUFFICIENT-REPUTATION)
        (asserts! false ERR-WORKER-NOT-FOUND)
      )
      true
    )
    
    ;; Update violation counter
    (var-set violation-counter report-id)
    
    ;; Create violation report
    (map-set violation-reports
      { report-id: report-id }
      {
        reporter: tx-sender,
        reported-worker: reported-worker,
        violation-type: violation-type,
        description: description,
        severity: severity,
        reported-date: stacks-block-height,
        status: "open",
        investigator: none,
        resolution-notes: "",
        resolution-date: none,
        is-anonymous: is-anonymous
      }
    )
    
    ;; Update reporter's violation count if not anonymous
    (if (not is-anonymous)
      (update-worker-violation-count tx-sender)
      true
    )
    
    ;; Update system statistics
    (update-system-stats "violation-reported")
    
    (ok report-id)
  )
)

;; File a formal dispute
(define-public (file-dispute
  (respondent (optional principal))
  (dispute-type (string-ascii 50))
  (description (string-ascii 400))
  (evidence-hash (string-ascii 64))
)
  (let (
    (dispute-id (+ (var-get dispute-counter) u1))
    (complainant-info (get-worker-by-address tx-sender))
    (resolution-deadline (+ stacks-block-height (var-get dispute-resolution-period)))
  )
    ;; Verify complainant exists and is active
    (asserts! (is-some complainant-info) ERR-WORKER-NOT-FOUND)
    
    (match complainant-info worker-data
      (begin
        (asserts! (is-eq (get status worker-data) "active") ERR-WORKER-INACTIVE)
        
        ;; Update dispute counter
        (var-set dispute-counter dispute-id)
        
        ;; Create dispute record
        (map-set disputes
          { dispute-id: dispute-id }
          {
            complainant: tx-sender,
            respondent: respondent,
            dispute-type: dispute-type,
            description: description,
            evidence-hash: evidence-hash,
            filed-date: stacks-block-height,
            resolution-deadline: resolution-deadline,
            status: "open",
            mediator: none,
            resolution: "",
            resolution-date: none,
            compensation-amount: u0
          }
        )
        
        ;; Update worker's dispute count
        (update-worker-dispute-count tx-sender)
        
        ;; Update system statistics
        (update-system-stats "dispute-filed")
        
        (ok dispute-id)
      )
      ERR-WORKER-NOT-FOUND
    )
  )
)

;; Resolve a violation report
(define-public (resolve-violation
  (report-id uint)
  (resolution-notes (string-ascii 200))
  (new-status (string-ascii 20))
)
  (let (
    (admin (var-get system-admin))
    (violation-info (map-get? violation-reports { report-id: report-id }))
  )
    ;; Only admin can resolve violations
    (asserts! (is-eq tx-sender admin) ERR-UNAUTHORIZED)
    (asserts! (is-some violation-info) ERR-VIOLATION-NOT-FOUND)
    
    (match violation-info violation-data
      (begin
        ;; Validate new status
        (asserts! (is-valid-resolution-status new-status) ERR-INVALID-STATUS)
        
        ;; Update violation report
        (map-set violation-reports
          { report-id: report-id }
          (merge violation-data {
            status: new-status,
            investigator: (some tx-sender),
            resolution-notes: resolution-notes,
            resolution-date: (some stacks-block-height)
          })
        )
        
        ;; Update system statistics if resolved
        (if (or (is-eq new-status "resolved") (is-eq new-status "dismissed"))
          (update-system-stats "violation-resolved")
          true
        )
        
        (ok true)
      )
      ERR-VIOLATION-NOT-FOUND
    )
  )
)

;; Resolve a dispute
(define-public (resolve-dispute
  (dispute-id uint)
  (resolution (string-ascii 300))
  (compensation-amount uint)
  (winner (optional principal))
)
  (let (
    (admin (var-get system-admin))
    (dispute-info (map-get? disputes { dispute-id: dispute-id }))
  )
    ;; Only admin can resolve disputes
    (asserts! (is-eq tx-sender admin) ERR-UNAUTHORIZED)
    (asserts! (is-some dispute-info) ERR-DISPUTE-NOT-FOUND)
    
    (match dispute-info dispute-data
      (begin
        (asserts! (not (is-eq (get status dispute-data) "resolved")) ERR-DISPUTE-ALREADY-RESOLVED)
        
        ;; Update dispute record
        (map-set disputes
          { dispute-id: dispute-id }
          (merge dispute-data {
            status: "resolved",
            mediator: (some tx-sender),
            resolution: resolution,
            resolution-date: (some stacks-block-height),
            compensation-amount: compensation-amount
          })
        )
        
        ;; Update winner's dispute statistics if specified
        (match winner winner-address
          (update-worker-dispute-win winner-address)
          true
        )
        
        ;; Update system statistics
        (update-system-stats "dispute-resolved")
        
        (ok true)
      )
      ERR-DISPUTE-NOT-FOUND
    )
  )
)

;; Track worker benefits
(define-public (track-benefits
  (worker-id uint)
  (benefit-type (string-ascii 30))
  (amount uint)
  (description (string-ascii 100))
)
  (let (
    (benefit-id (+ (var-get benefit-counter) u1))
    (admin (var-get system-admin))
  )
    ;; Only admin can track benefits
    (asserts! (is-eq tx-sender admin) ERR-UNAUTHORIZED)
    
    ;; Verify worker exists
    (asserts! (is-some (map-get? workers { worker-id: worker-id })) ERR-WORKER-NOT-FOUND)
    
    ;; Update benefit counter
    (var-set benefit-counter benefit-id)
    
    ;; Create benefit record
    (map-set worker-benefits
      { benefit-id: benefit-id }
      {
        worker-id: worker-id,
        benefit-type: benefit-type,
        amount: amount,
        description: description,
        granted-date: stacks-block-height,
        granted-by: tx-sender,
        is-active: true
      }
    )
    
    ;; Update worker's total benefits
    (update-worker-benefits worker-id amount)
    
    ;; Update system statistics
    (update-system-stats "benefit-granted")
    
    (ok benefit-id)
  )
)

;; Helper functions
(define-private (get-worker-by-address (address principal))
  (match (map-get? worker-addresses { address: address })
    worker-id-data (map-get? workers { worker-id: (get worker-id worker-id-data) })
    none
  )
)

(define-private (is-valid-violation-type (violation-type (string-ascii 50)))
  (or (is-eq violation-type "harassment")
      (or (is-eq violation-type "discrimination")
          (or (is-eq violation-type "unsafe-conditions")
              (or (is-eq violation-type "wage-theft")
                  (is-eq violation-type "overtime-violation")))))
)

(define-private (is-valid-severity (severity (string-ascii 10)))
  (or (is-eq severity "low")
      (or (is-eq severity "medium")
          (or (is-eq severity "high")
              (is-eq severity "critical"))))
)

(define-private (is-valid-resolution-status (status (string-ascii 20)))
  (or (is-eq status "resolved")
      (or (is-eq status "dismissed")
          (is-eq status "investigating")))
)

(define-private (update-worker-violation-count (worker-address principal))
  (match (get-worker-by-address worker-address)
    worker-data
    (match (map-get? worker-addresses { address: worker-address })
      worker-id-data
      (map-set workers
        { worker-id: (get worker-id worker-id-data) }
        (merge worker-data { violations-reported: (+ (get violations-reported worker-data) u1) })
      )
      false
    )
    false
  )
)

(define-private (update-worker-dispute-count (worker-address principal))
  (match (get-worker-by-address worker-address)
    worker-data
    (match (map-get? worker-addresses { address: worker-address })
      worker-id-data
      (map-set workers
        { worker-id: (get worker-id worker-id-data) }
        (merge worker-data { disputes-filed: (+ (get disputes-filed worker-data) u1) })
      )
      false
    )
    false
  )
)

(define-private (update-worker-dispute-win (worker-address principal))
  (match (get-worker-by-address worker-address)
    worker-data
    (match (map-get? worker-addresses { address: worker-address })
      worker-id-data
      (map-set workers
        { worker-id: (get worker-id worker-id-data) }
        (merge worker-data { disputes-won: (+ (get disputes-won worker-data) u1) })
      )
      false
    )
    false
  )
)

(define-private (update-worker-benefits (worker-id uint) (amount uint))
  (match (map-get? workers { worker-id: worker-id })
    worker-data
    (map-set workers
      { worker-id: worker-id }
      (merge worker-data { total-benefits: (+ (get total-benefits worker-data) amount) })
    )
    false
  )
)

(define-private (update-system-stats (action (string-ascii 20)))
  (let (
    (current-stats (default-to
      { total-workers: u0, active-workers: u0, total-violations: u0, resolved-violations: u0, total-disputes: u0, resolved-disputes: u0, total-benefits-granted: u0, last-updated: u0 }
      (map-get? system-stats { key: "main" })
    ))
  )
    (map-set system-stats
      { key: "main" }
      (merge current-stats {
        total-workers: (if (is-eq action "worker-registered") (+ (get total-workers current-stats) u1) (get total-workers current-stats)),
        active-workers: (if (is-eq action "worker-registered") (+ (get active-workers current-stats) u1) (get active-workers current-stats)),
        total-violations: (if (is-eq action "violation-reported") (+ (get total-violations current-stats) u1) (get total-violations current-stats)),
        resolved-violations: (if (is-eq action "violation-resolved") (+ (get resolved-violations current-stats) u1) (get resolved-violations current-stats)),
        total-disputes: (if (is-eq action "dispute-filed") (+ (get total-disputes current-stats) u1) (get total-disputes current-stats)),
        resolved-disputes: (if (is-eq action "dispute-resolved") (+ (get resolved-disputes current-stats) u1) (get resolved-disputes current-stats)),
        total-benefits-granted: (if (is-eq action "benefit-granted") (+ (get total-benefits-granted current-stats) u1) (get total-benefits-granted current-stats)),
        last-updated: stacks-block-height
      })
    )
  )
)

;; Read-only functions

;; Get worker profile
(define-read-only (get-worker-profile (worker-id uint))
  (map-get? workers { worker-id: worker-id })
)

;; Get worker by wallet address
(define-read-only (get-worker-by-wallet (address principal))
  (get-worker-by-address address)
)

;; Get violation report
(define-read-only (get-violation-report (report-id uint))
  (map-get? violation-reports { report-id: report-id })
)

;; Get dispute details
(define-read-only (get-dispute-details (dispute-id uint))
  (map-get? disputes { dispute-id: dispute-id })
)

;; Get worker benefits
(define-read-only (get-worker-benefits (benefit-id uint))
  (map-get? worker-benefits { benefit-id: benefit-id })
)

;; Get system statistics
(define-read-only (get-system-stats)
  (map-get? system-stats { key: "main" })
)

;; Get current counters
(define-read-only (get-worker-count)
  (var-get worker-counter)
)

(define-read-only (get-violation-count)
  (var-get violation-counter)
)

(define-read-only (get-dispute-count)
  (var-get dispute-counter)
)

(define-read-only (get-benefit-count)
  (var-get benefit-counter)
)

;; Get system admin
(define-read-only (get-system-admin)
  (var-get system-admin)
)

;; Check if system is initialized
(define-read-only (is-system-initialized)
  (var-get system-initialized)
)

;; Get system configuration
(define-read-only (get-system-config)
  {
    minimum-reputation-for-reporting: (var-get minimum-reputation-for-reporting),
    dispute-resolution-period: (var-get dispute-resolution-period),
    max-violations-before-review: (var-get max-violations-before-review)
  }
)

;; title: worker-rights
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

