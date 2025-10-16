;; WorkDAO - DAO-Based Co-Working Spaces Main Contract
;; This contract handles member management, governance, and treasury operations

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-member (err u101))
(define-constant err-member-exists (err u102))
(define-constant err-invalid-proposal (err u103))
(define-constant err-voting-closed (err u104))
(define-constant err-already-voted (err u105))
(define-constant err-insufficient-funds (err u106))
(define-constant err-invalid-tier (err u107))
(define-constant err-proposal-not-found (err u108))
(define-constant err-quorum-not-met (err u109))
(define-constant err-proposal-expired (err u110))

;; Membership tier constants
(define-constant tier-basic "basic")
(define-constant tier-premium "premium")
(define-constant tier-founding "founding")

;; Voting constants
(define-constant voting-period u1008) ;; ~7 days in blocks
(define-constant quorum-threshold u20) ;; 20% minimum
(define-constant basic-voting-power u1)
(define-constant premium-voting-power u2)
(define-constant founding-voting-power u3)

;; Membership fee constants (in microSTX)
(define-constant basic-fee u1000000) ;; 1 STX
(define-constant premium-fee u5000000) ;; 5 STX
(define-constant founding-fee u10000000) ;; 10 STX

;; Data Variables
(define-data-var next-member-id uint u1)
(define-data-var next-proposal-id uint u1)
(define-data-var total-members uint u0)
(define-data-var treasury-balance uint u0)

;; Member Data Structure
(define-map members
  { member-id: uint }
  {
    wallet-address: principal,
    name: (string-ascii 50),
    membership-date: uint,
    membership-tier: (string-ascii 20),
    voting-power: uint,
    is-active: bool,
    total-votes-cast: uint,
    membership-fees-paid: uint
  }
)

;; Map wallet addresses to member IDs for quick lookup
(define-map wallet-to-member
  { wallet: principal }
  { member-id: uint }
)

;; Proposal Data Structure
(define-map proposals
  { proposal-id: uint }
  {
    title: (string-ascii 100),
    description: (string-ascii 500),
    proposer: principal,
    created-at: uint,
    voting-deadline: uint,
    proposal-type: (string-ascii 30),
    status: (string-ascii 20),
    yes-votes: uint,
    no-votes: uint,
    total-voters: uint,
    required-quorum: uint,
    execution-block: (optional uint)
  }
)

;; Vote tracking
(define-map votes
  { proposal-id: uint, voter: principal }
  {
    vote: bool, ;; true = yes, false = no
    voting-power: uint,
    timestamp: uint
  }
)

;; Treasury tracking
(define-map treasury-transactions
  { tx-id: uint }
  {
    amount: uint,
    transaction-type: (string-ascii 20),
    description: (string-ascii 100),
    timestamp: uint,
    member-id: (optional uint)
  }
)

(define-data-var next-tx-id uint u1)

;; Read-only functions

;; Get member information by member ID
(define-read-only (get-member-by-id (member-id uint))
  (map-get? members { member-id: member-id })
)

;; Get member information by wallet address
(define-read-only (get-member-by-wallet (wallet principal))
  (match (map-get? wallet-to-member { wallet: wallet })
    member-data (get-member-by-id (get member-id member-data))
    none
  )
)

;; Check if address is a member
(define-read-only (is-member (wallet principal))
  (is-some (get-member-by-wallet wallet))
)

;; Get proposal details
(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals { proposal-id: proposal-id })
)

;; Get vote details
(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? votes { proposal-id: proposal-id, voter: voter })
)

;; Check if user has voted on proposal
(define-read-only (has-voted (proposal-id uint) (voter principal))
  (is-some (get-vote proposal-id voter))
)

;; Get contract stats
(define-read-only (get-dao-stats)
  {
    total-members: (var-get total-members),
    treasury-balance: (var-get treasury-balance),
    next-member-id: (var-get next-member-id),
    next-proposal-id: (var-get next-proposal-id)
  }
)

;; Calculate voting power based on membership tier
(define-read-only (calculate-voting-power (tier (string-ascii 20)))
  (if (is-eq tier tier-founding)
    founding-voting-power
    (if (is-eq tier tier-premium)
      premium-voting-power
      basic-voting-power
    )
  )
)

;; Get membership fee for tier
(define-read-only (get-membership-fee (tier (string-ascii 20)))
  (if (is-eq tier tier-founding)
    founding-fee
    (if (is-eq tier tier-premium)
      premium-fee
      basic-fee
    )
  )
)

;; Check if proposal has met quorum
(define-read-only (check-quorum (proposal-id uint))
  (match (get-proposal proposal-id)
    proposal
    (let (
      (total-votes (+ (get yes-votes proposal) (get no-votes proposal)))
      (required (get required-quorum proposal))
    )
      (>= total-votes required)
    )
    false
  )
)

;; Public functions

;; Register as a new member
(define-public (register-member (name (string-ascii 50)) (tier (string-ascii 20)))
  (let (
    (member-id (var-get next-member-id))
    (fee (get-membership-fee tier))
    (voting-power (calculate-voting-power tier))
  )
    ;; Validate tier
    (asserts! (or (is-eq tier tier-basic) (or (is-eq tier tier-premium) (is-eq tier tier-founding))) err-invalid-tier)
    
    ;; Check if already a member
    (asserts! (is-none (get-member-by-wallet tx-sender)) err-member-exists)
    
    ;; Transfer membership fee
    (try! (stx-transfer? fee tx-sender contract-owner))
    
    ;; Create member record
    (map-set members
      { member-id: member-id }
      {
        wallet-address: tx-sender,
        name: name,
        membership-date: stacks-block-height,
        membership-tier: tier,
        voting-power: voting-power,
        is-active: true,
        total-votes-cast: u0,
        membership-fees-paid: fee
      }
    )
    
    ;; Map wallet to member ID
    (map-set wallet-to-member
      { wallet: tx-sender }
      { member-id: member-id }
    )
    
    ;; Update counters
    (var-set next-member-id (+ member-id u1))
    (var-set total-members (+ (var-get total-members) u1))
    (var-set treasury-balance (+ (var-get treasury-balance) fee))
    
    ;; Record treasury transaction
    (map-set treasury-transactions
      { tx-id: (var-get next-tx-id) }
      {
        amount: fee,
        transaction-type: "membership-fee",
        description: "New member registration fee",
        timestamp: stacks-block-height,
        member-id: (some member-id)
      }
    )
    (var-set next-tx-id (+ (var-get next-tx-id) u1))
    
    (ok member-id)
  )
)

;; Upgrade membership tier
(define-public (upgrade-membership (new-tier (string-ascii 20)))
  (match (get-member-by-wallet tx-sender)
    member
    (let (
      (member-id (unwrap! (map-get? wallet-to-member { wallet: tx-sender }) err-not-member))
      (current-fee (get membership-fees-paid member))
      (new-fee (get-membership-fee new-tier))
      (upgrade-fee (if (> new-fee current-fee) (- new-fee current-fee) u0))
      (new-voting-power (calculate-voting-power new-tier))
    )
      ;; Validate tier upgrade
      (asserts! (or (is-eq new-tier tier-premium) (is-eq new-tier tier-founding)) err-invalid-tier)
      (asserts! (> new-fee current-fee) err-invalid-tier)
      
      ;; Transfer upgrade fee if required
      (if (> upgrade-fee u0)
        (begin
          (try! (stx-transfer? upgrade-fee tx-sender contract-owner))
          true
        )
        true
      )
      
      ;; Update member record
      (map-set members
        { member-id: (get member-id member-id) }
        (merge member {
          membership-tier: new-tier,
          voting-power: new-voting-power,
          membership-fees-paid: new-fee
        })
      )
      
      ;; Update treasury
      (var-set treasury-balance (+ (var-get treasury-balance) upgrade-fee))
      
      ;; Record transaction if there was an upgrade fee
      (if (> upgrade-fee u0)
        (begin
          (map-set treasury-transactions
            { tx-id: (var-get next-tx-id) }
            {
              amount: upgrade-fee,
              transaction-type: "upgrade-fee",
              description: "Membership tier upgrade fee",
              timestamp: stacks-block-height,
              member-id: (some (get member-id member-id))
            }
          )
          (var-set next-tx-id (+ (var-get next-tx-id) u1))
          true
        )
        true
      )
      
      (ok true)
    )
    err-not-member
  )
)

;; Create a new proposal
(define-public (create-proposal 
  (title (string-ascii 100)) 
  (description (string-ascii 500)) 
  (proposal-type (string-ascii 30))
)
  (let (
    (proposal-id (var-get next-proposal-id))
    (quorum-required (/ (* (var-get total-members) quorum-threshold) u100))
  )
    ;; Check if sender is a member
    (asserts! (is-member tx-sender) err-not-member)
    
    ;; Create proposal
    (map-set proposals
      { proposal-id: proposal-id }
      {
        title: title,
        description: description,
        proposer: tx-sender,
        created-at: stacks-block-height,
        voting-deadline: (+ stacks-block-height voting-period),
        proposal-type: proposal-type,
        status: "active",
        yes-votes: u0,
        no-votes: u0,
        total-voters: u0,
        required-quorum: quorum-required,
        execution-block: none
      }
    )
    
    ;; Update counter
    (var-set next-proposal-id (+ proposal-id u1))
    
    (ok proposal-id)
  )
)

;; Cast a vote on a proposal
(define-public (cast-vote (proposal-id uint) (vote-yes bool))
  (match (get-member-by-wallet tx-sender)
    member
    (match (get-proposal proposal-id)
      proposal
      (let (
        (voting-power (get voting-power member))
        (member-id-data (unwrap! (map-get? wallet-to-member { wallet: tx-sender }) err-not-member))
        (member-id (get member-id member-id-data))
      )
        ;; Check if voting is still open
        (asserts! (<= stacks-block-height (get voting-deadline proposal)) err-voting-closed)
        (asserts! (is-eq (get status proposal) "active") err-voting-closed)
        
        ;; Check if already voted
        (asserts! (is-none (get-vote proposal-id tx-sender)) err-already-voted)
        
        ;; Record vote
        (map-set votes
          { proposal-id: proposal-id, voter: tx-sender }
          {
            vote: vote-yes,
            voting-power: voting-power,
            timestamp: stacks-block-height
          }
        )
        
        ;; Update proposal vote counts
        (map-set proposals
          { proposal-id: proposal-id }
          (merge proposal {
            yes-votes: (if vote-yes (+ (get yes-votes proposal) voting-power) (get yes-votes proposal)),
            no-votes: (if vote-yes (get no-votes proposal) (+ (get no-votes proposal) voting-power)),
            total-voters: (+ (get total-voters proposal) u1)
          })
        )
        
        ;; Update member vote count
        (map-set members
          { member-id: member-id }
          (merge member {
            total-votes-cast: (+ (get total-votes-cast member) u1)
          })
        )
        
        (ok true)
      )
      err-proposal-not-found
    )
    err-not-member
  )
)

;; Execute a proposal (can be called by any member after voting period)
(define-public (execute-proposal (proposal-id uint))
  (match (get-proposal proposal-id)
    proposal
    (let (
      (total-votes (+ (get yes-votes proposal) (get no-votes proposal)))
      (yes-percentage (if (> total-votes u0) (/ (* (get yes-votes proposal) u100) total-votes) u0))
    )
      ;; Check if voting period has ended
      (asserts! (> stacks-block-height (get voting-deadline proposal)) err-voting-closed)
      
      ;; Check if proposal is still active
      (asserts! (is-eq (get status proposal) "active") err-invalid-proposal)
      
      ;; Check if quorum was met
      (asserts! (check-quorum proposal-id) err-quorum-not-met)
      
      ;; Determine outcome (simple majority)
      (let (
        (new-status (if (>= yes-percentage u51) "approved" "rejected"))
      )
        ;; Update proposal status
        (map-set proposals
          { proposal-id: proposal-id }
          (merge proposal {
            status: new-status,
            execution-block: (some stacks-block-height)
          })
        )
        
        (ok new-status)
      )
    )
    err-proposal-not-found
  )
)

;; Deactivate member (admin only)
(define-public (deactivate-member (member-id uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (match (get-member-by-id member-id)
      member
      (begin
        (map-set members
          { member-id: member-id }
          (merge member { is-active: false })
        )
        (var-set total-members (- (var-get total-members) u1))
        (ok true)
      )
      err-not-member
    )
  )
)

;; Emergency pause function (admin only)
(define-public (emergency-pause)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    ;; In a real implementation, this would set a pause flag
    ;; and prevent most contract functions from executing
    (ok true)
  )
)

;; title: work-dao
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

