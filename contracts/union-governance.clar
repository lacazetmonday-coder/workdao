;; Union Governance Smart Contract
;; A comprehensive blockchain-based democratic governance system for labor unions

;; Error codes
(define-constant ERR-UNAUTHORIZED (err u100))
(define-constant ERR-MEMBER-NOT-FOUND (err u101))
(define-constant ERR-MEMBER-ALREADY-EXISTS (err u102))
(define-constant ERR-PROPOSAL-NOT-FOUND (err u103))
(define-constant ERR-PROPOSAL-EXPIRED (err u104))
(define-constant ERR-ALREADY-VOTED (err u105))
(define-constant ERR-VOTING-CLOSED (err u106))
(define-constant ERR-INSUFFICIENT-VOTING-POWER (err u107))
(define-constant ERR-INVALID-PROPOSAL-TYPE (err u108))
(define-constant ERR-QUORUM-NOT-MET (err u109))
(define-constant ERR-PROPOSAL-NOT-APPROVED (err u110))
(define-constant ERR-MEMBER-INACTIVE (err u111))

;; Contract owner and DAO admin
(define-data-var dao-admin principal tx-sender)
(define-data-var dao-initialized bool false)

;; Counters for unique IDs
(define-data-var member-counter uint u0)
(define-data-var proposal-counter uint u0)

;; Governance parameters
(define-data-var voting-period uint u1008) ;; ~7 days in blocks
(define-data-var minimum-quorum-percentage uint u20) ;; 20%
(define-data-var approval-threshold-percentage uint u51) ;; 51%
(define-data-var minimum-voting-power uint u1)

;; Member information and management
(define-map members
  { member-id: uint }
  {
    wallet-address: principal,
    name: (string-ascii 50),
    membership-date: uint,
    voting-power: uint,
    is-active: bool,
    reputation-score: uint,
    proposals-created: uint,
    votes-cast: uint
  }
)

;; Member address to ID mapping for quick lookups
(define-map member-addresses
  { address: principal }
  { member-id: uint }
)

;; Proposal information and management
(define-map proposals
  { proposal-id: uint }
  {
    title: (string-ascii 100),
    description: (string-ascii 500),
    proposer: principal,
    created-at: uint,
    voting-deadline: uint,
    proposal-type: (string-ascii 20), ;; "policy", "budget", "member", "emergency"
    status: (string-ascii 20), ;; "active", "approved", "rejected", "executed"
    yes-votes: uint,
    no-votes: uint,
    abstain-votes: uint,
    total-voting-power: uint,
    required-quorum: uint,
    execution-data: (string-ascii 200)
  }
)

;; Vote tracking to prevent double voting
(define-map member-votes
  { member-id: uint, proposal-id: uint }
  {
    vote: (string-ascii 10), ;; "yes", "no", "abstain"
    voting-power-used: uint,
    vote-timestamp: uint
  }
)

;; DAO statistics and metrics
(define-map dao-stats
  { key: (string-ascii 20) }
  {
    total-members: uint,
    active-members: uint,
    total-proposals: uint,
    approved-proposals: uint,
    total-votes-cast: uint,
    last-updated: uint
  }
)

;; Initialize the DAO
(define-public (initialize-dao (dao-name (string-ascii 50)))
  (begin
    (asserts! (is-eq tx-sender (var-get dao-admin)) ERR-UNAUTHORIZED)
    (asserts! (not (var-get dao-initialized)) ERR-MEMBER-ALREADY-EXISTS)
    
    ;; Initialize DAO statistics
    (map-set dao-stats
      { key: "main" }
      {
        total-members: u0,
        active-members: u0,
        total-proposals: u0,
        approved-proposals: u0,
        total-votes-cast: u0,
        last-updated: stacks-block-height
      }
    )
    
    ;; Mark DAO as initialized
    (var-set dao-initialized true)
    
    (ok true)
  )
)

;; Register a new union member
(define-public (register-member (name (string-ascii 50)) (initial-voting-power uint))
  (let (
    (member-id (+ (var-get member-counter) u1))
    (admin (var-get dao-admin))
  )
    ;; Only admin can register new members initially
    (asserts! (is-eq tx-sender admin) ERR-UNAUTHORIZED)
    (asserts! (var-get dao-initialized) ERR-UNAUTHORIZED)
    
    ;; Check if member already exists
    (asserts! (is-none (map-get? member-addresses { address: tx-sender })) ERR-MEMBER-ALREADY-EXISTS)
    
    ;; Update member counter
    (var-set member-counter member-id)
    
    ;; Create member record
    (map-set members
      { member-id: member-id }
      {
        wallet-address: tx-sender,
        name: name,
        membership-date: stacks-block-height,
        voting-power: initial-voting-power,
        is-active: true,
        reputation-score: u100, ;; Start with neutral reputation
        proposals-created: u0,
        votes-cast: u0
      }
    )
    
    ;; Create address mapping
    (map-set member-addresses
      { address: tx-sender }
      { member-id: member-id }
    )
    
    ;; Update DAO statistics
    (update-dao-stats "member-added")
    
    (ok member-id)
  )
)

;; Create a new governance proposal
(define-public (create-proposal
  (title (string-ascii 100))
  (description (string-ascii 500))
  (proposal-type (string-ascii 20))
  (execution-data (string-ascii 200))
)
  (let (
    (proposal-id (+ (var-get proposal-counter) u1))
    (member-info (get-member-by-address tx-sender))
    (voting-deadline (+ stacks-block-height (var-get voting-period)))
    (required-quorum (calculate-required-quorum))
  )
    ;; Verify member exists and is active
    (asserts! (is-some member-info) ERR-MEMBER-NOT-FOUND)
    
    (match member-info member-data
      (begin
        (asserts! (get is-active member-data) ERR-MEMBER-INACTIVE)
        (asserts! (>= (get voting-power member-data) (var-get minimum-voting-power)) ERR-INSUFFICIENT-VOTING-POWER)
        
        ;; Validate proposal type
        (asserts! (is-valid-proposal-type proposal-type) ERR-INVALID-PROPOSAL-TYPE)
        
        ;; Update proposal counter
        (var-set proposal-counter proposal-id)
        
        ;; Create proposal record
        (map-set proposals
          { proposal-id: proposal-id }
          {
            title: title,
            description: description,
            proposer: tx-sender,
            created-at: stacks-block-height,
            voting-deadline: voting-deadline,
            proposal-type: proposal-type,
            status: "active",
            yes-votes: u0,
            no-votes: u0,
            abstain-votes: u0,
            total-voting-power: u0,
            required-quorum: required-quorum,
            execution-data: execution-data
          }
        )
        
        ;; Update member's proposal count
        (update-member-proposal-count tx-sender)
        
        ;; Update DAO statistics
        (update-dao-stats "proposal-created")
        
        (ok proposal-id)
      )
      ERR-MEMBER-NOT-FOUND
    )
  )
)

;; Cast a vote on a proposal
(define-public (cast-vote (proposal-id uint) (vote (string-ascii 10)))
  (let (
    (member-info (get-member-by-address tx-sender))
    (proposal-info (map-get? proposals { proposal-id: proposal-id }))
  )
    ;; Verify member exists and is active
    (asserts! (is-some member-info) ERR-MEMBER-NOT-FOUND)
    (asserts! (is-some proposal-info) ERR-PROPOSAL-NOT-FOUND)
    
    (match member-info member-data
      (match proposal-info proposal-data
        (begin
          (asserts! (get is-active member-data) ERR-MEMBER-INACTIVE)
          (asserts! (is-eq (get status proposal-data) "active") ERR-VOTING-CLOSED)
          (asserts! (<= stacks-block-height (get voting-deadline proposal-data)) ERR-PROPOSAL-EXPIRED)
          
          ;; Check if member already voted
          (let ((member-id-opt (map-get? member-addresses { address: tx-sender })))
            (match member-id-opt member-id-data
              (begin
                (asserts! (is-none (map-get? member-votes { member-id: (get member-id member-id-data), proposal-id: proposal-id })) ERR-ALREADY-VOTED)
                
                ;; Validate vote type
                (asserts! (is-valid-vote vote) ERR-UNAUTHORIZED)
                
                ;; Record the vote
                (map-set member-votes
                  { member-id: (get member-id member-id-data), proposal-id: proposal-id }
                  {
                    vote: vote,
                    voting-power-used: (get voting-power member-data),
                    vote-timestamp: stacks-block-height
                  }
                )
                
                ;; Update proposal vote tallies
                (update-proposal-votes proposal-id vote (get voting-power member-data))
                
                ;; Update member vote count
                (update-member-vote-count tx-sender)
                
                ;; Update DAO statistics
                (update-dao-stats "vote-cast")
                
                (ok true)
              )
              ERR-MEMBER-NOT-FOUND
            )
          )
        )
        ERR-PROPOSAL-NOT-FOUND
      )
      ERR-MEMBER-NOT-FOUND
    )
  )
)

;; Execute an approved proposal
(define-public (execute-proposal (proposal-id uint))
  (let (
    (proposal-info (map-get? proposals { proposal-id: proposal-id }))
    (admin (var-get dao-admin))
  )
    (asserts! (is-some proposal-info) ERR-PROPOSAL-NOT-FOUND)
    
    (match proposal-info proposal-data
      (begin
        ;; Only admin or proposer can execute
        (asserts! (or (is-eq tx-sender admin) (is-eq tx-sender (get proposer proposal-data))) ERR-UNAUTHORIZED)
        (asserts! (is-eq (get status proposal-data) "approved") ERR-PROPOSAL-NOT-APPROVED)
        
        ;; Mark proposal as executed
        (map-set proposals
          { proposal-id: proposal-id }
          (merge proposal-data { status: "executed" })
        )
        
        ;; Update DAO statistics
        (update-dao-stats "proposal-executed")
        
        (ok true)
      )
      ERR-PROPOSAL-NOT-FOUND
    )
  )
)

;; Update proposal vote tallies
(define-private (update-proposal-votes (proposal-id uint) (vote (string-ascii 10)) (voting-power uint))
  (match (map-get? proposals { proposal-id: proposal-id })
    proposal-data
    (let (
      (new-yes (if (is-eq vote "yes") (+ (get yes-votes proposal-data) voting-power) (get yes-votes proposal-data)))
      (new-no (if (is-eq vote "no") (+ (get no-votes proposal-data) voting-power) (get no-votes proposal-data)))
      (new-abstain (if (is-eq vote "abstain") (+ (get abstain-votes proposal-data) voting-power) (get abstain-votes proposal-data)))
      (new-total-power (+ (get total-voting-power proposal-data) voting-power))
      (total-votes (+ new-yes new-no new-abstain))
      (approval-threshold (/ (* total-votes (var-get approval-threshold-percentage)) u100))
      (quorum-met (>= new-total-power (get required-quorum proposal-data)))
      (proposal-approved (and quorum-met (>= new-yes approval-threshold)))
      (voting-ended (> stacks-block-height (get voting-deadline proposal-data)))
      (new-status (if (and voting-ended proposal-approved) "approved" 
                    (if voting-ended "rejected" "active")))
    )
      (map-set proposals
        { proposal-id: proposal-id }
        (merge proposal-data {
          yes-votes: new-yes,
          no-votes: new-no,
          abstain-votes: new-abstain,
          total-voting-power: new-total-power,
          status: new-status
        })
      )
      true
    )
    false
  )
)

;; Helper functions
(define-private (get-member-by-address (address principal))
  (match (map-get? member-addresses { address: address })
    member-id-data (map-get? members { member-id: (get member-id member-id-data) })
    none
  )
)

(define-private (is-valid-proposal-type (proposal-type (string-ascii 20)))
  (or (is-eq proposal-type "policy")
      (or (is-eq proposal-type "budget")
          (or (is-eq proposal-type "member")
              (is-eq proposal-type "emergency"))))
)

(define-private (is-valid-vote (vote (string-ascii 10)))
  (or (is-eq vote "yes") (or (is-eq vote "no") (is-eq vote "abstain")))
)

(define-private (calculate-required-quorum)
  (let (
    (stats (default-to 
      { total-members: u1, active-members: u1, total-proposals: u0, approved-proposals: u0, total-votes-cast: u0, last-updated: u0 }
      (map-get? dao-stats { key: "main" })
    ))
  )
    (/ (* (get active-members stats) (var-get minimum-quorum-percentage)) u100)
  )
)

(define-private (update-member-proposal-count (member-address principal))
  (match (get-member-by-address member-address)
    member-data
    (match (map-get? member-addresses { address: member-address })
      member-id-data
      (map-set members
        { member-id: (get member-id member-id-data) }
        (merge member-data { proposals-created: (+ (get proposals-created member-data) u1) })
      )
      false
    )
    false
  )
)

(define-private (update-member-vote-count (member-address principal))
  (match (get-member-by-address member-address)
    member-data
    (match (map-get? member-addresses { address: member-address })
      member-id-data
      (map-set members
        { member-id: (get member-id member-id-data) }
        (merge member-data { votes-cast: (+ (get votes-cast member-data) u1) })
      )
      false
    )
    false
  )
)

(define-private (update-dao-stats (action (string-ascii 20)))
  (let (
    (current-stats (default-to
      { total-members: u0, active-members: u0, total-proposals: u0, approved-proposals: u0, total-votes-cast: u0, last-updated: u0 }
      (map-get? dao-stats { key: "main" })
    ))
  )
    (map-set dao-stats
      { key: "main" }
      (merge current-stats {
        total-members: (if (is-eq action "member-added") (+ (get total-members current-stats) u1) (get total-members current-stats)),
        active-members: (if (is-eq action "member-added") (+ (get active-members current-stats) u1) (get active-members current-stats)),
        total-proposals: (if (is-eq action "proposal-created") (+ (get total-proposals current-stats) u1) (get total-proposals current-stats)),
        total-votes-cast: (if (is-eq action "vote-cast") (+ (get total-votes-cast current-stats) u1) (get total-votes-cast current-stats)),
        last-updated: stacks-block-height
      })
    )
  )
)

;; Read-only functions

;; Get member information
(define-read-only (get-member-info (member-id uint))
  (map-get? members { member-id: member-id })
)

;; Get member by address
(define-read-only (get-member-by-wallet (address principal))
  (get-member-by-address address)
)

;; Get proposal details
(define-read-only (get-proposal-details (proposal-id uint))
  (map-get? proposals { proposal-id: proposal-id })
)

;; Get voting results for a proposal
(define-read-only (get-voting-results (proposal-id uint))
  (match (map-get? proposals { proposal-id: proposal-id })
    proposal-data (some {
      proposal-id: proposal-id,
      yes-votes: (get yes-votes proposal-data),
      no-votes: (get no-votes proposal-data),
      abstain-votes: (get abstain-votes proposal-data),
      total-voting-power: (get total-voting-power proposal-data),
      required-quorum: (get required-quorum proposal-data),
      status: (get status proposal-data)
    })
    none
  )
)

;; Get member's vote on a proposal
(define-read-only (get-member-vote (member-id uint) (proposal-id uint))
  (map-get? member-votes { member-id: member-id, proposal-id: proposal-id })
)

;; Get DAO statistics
(define-read-only (get-dao-stats)
  (map-get? dao-stats { key: "main" })
)

;; Get governance parameters
(define-read-only (get-governance-params)
  {
    voting-period: (var-get voting-period),
    minimum-quorum-percentage: (var-get minimum-quorum-percentage),
    approval-threshold-percentage: (var-get approval-threshold-percentage),
    minimum-voting-power: (var-get minimum-voting-power)
  }
)

;; Get current counters
(define-read-only (get-member-count)
  (var-get member-counter)
)

(define-read-only (get-proposal-count)
  (var-get proposal-counter)
)

;; Get DAO admin
(define-read-only (get-dao-admin)
  (var-get dao-admin)
)

;; Check if DAO is initialized
(define-read-only (is-dao-initialized)
  (var-get dao-initialized)
)

;; title: union-governance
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

