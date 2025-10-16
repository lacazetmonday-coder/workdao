;; Space Management Contract - WorkDAO Co-Working Spaces
;; This contract handles space inventory, bookings, and resource management

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-authorized (err u201))
(define-constant err-space-not-found (err u202))
(define-constant err-booking-not-found (err u203))
(define-constant err-space-unavailable (err u204))
(define-constant err-booking-conflict (err u205))
(define-constant err-invalid-time (err u206))
(define-constant err-booking-too-late (err u207))
(define-constant err-insufficient-payment (err u208))
(define-constant err-space-already-exists (err u209))
(define-constant err-booking-expired (err u210))
(define-constant err-cannot-cancel (err u211))

;; Space type constants
(define-constant space-type-desk "desk")
(define-constant space-type-meeting-room "meeting-room")
(define-constant space-type-phone-booth "phone-booth")
(define-constant space-type-lounge "lounge")
(define-constant space-type-event-space "event-space")

;; Booking status constants
(define-constant status-active "active")
(define-constant status-completed "completed")
(define-constant status-cancelled "cancelled")
(define-constant status-no-show "no-show")

;; Time constants
(define-constant min-booking-advance u6) ;; Minimum 6 blocks advance booking
(define-constant max-booking-duration u144) ;; Maximum 24 hours (144 blocks)
(define-constant cancellation-deadline u6) ;; Must cancel at least 6 blocks before

;; Data Variables
(define-data-var next-space-id uint u1)
(define-data-var next-booking-id uint u1)
(define-data-var total-spaces uint u0)
(define-data-var total-bookings uint u0)
(define-data-var total-revenue uint u0)

;; Space Data Structure
(define-map spaces
  { space-id: uint }
  {
    name: (string-ascii 50),
    space-type: (string-ascii 30),
    capacity: uint,
    hourly-rate: uint,
    amenities: (string-ascii 200),
    is-available: bool,
    location: (string-ascii 100),
    total-bookings: uint,
    total-revenue: uint,
    created-by: principal,
    created-at: uint
  }
)

;; Booking Data Structure
(define-map bookings
  { booking-id: uint }
  {
    member-address: principal,
    space-id: uint,
    start-time: uint,
    end-time: uint,
    booking-date: uint,
    status: (string-ascii 20),
    total-cost: uint,
    payment-confirmed: bool,
    special-requests: (string-ascii 200),
    created-at: uint
  }
)

;; Space availability tracking (for real-time checks)
(define-map space-bookings
  { space-id: uint, time-slot: uint }
  {
    booking-id: uint,
    is-occupied: bool
  }
)

;; Member booking history tracking
(define-map member-bookings
  { member-address: principal, booking-index: uint }
  { booking-id: uint }
)

(define-map member-booking-count
  { member-address: principal }
  { count: uint }
)

;; Revenue tracking
(define-map daily-revenue
  { date: uint }
  {
    total-amount: uint,
    booking-count: uint
  }
)

;; Space usage analytics
(define-map space-analytics
  { space-id: uint, date: uint }
  {
    hours-booked: uint,
    unique-users: uint,
    revenue: uint
  }
)

;; Read-only functions

;; Get space information
(define-read-only (get-space (space-id uint))
  (map-get? spaces { space-id: space-id })
)

;; Get booking information
(define-read-only (get-booking (booking-id uint))
  (map-get? bookings { booking-id: booking-id })
)

;; Check if space is available for a time range
(define-read-only (check-availability (space-id uint) (start-time uint) (end-time uint))
  (let (
    (space (unwrap! (get-space space-id) false))
    (is-space-available (get is-available space))
  )
    (if (not is-space-available)
      false
      (check-time-slot-availability space-id start-time end-time)
    )
  )
)

;; Helper function to check time slot availability
(define-read-only (check-time-slot-availability (space-id uint) (start-time uint) (end-time uint))
  (let (
    (current-time start-time)
  )
    ;; In a full implementation, this would iterate through time slots
    ;; For now, we'll do a simplified check
    (is-none (map-get? space-bookings { space-id: space-id, time-slot: start-time }))
  )
)

;; Calculate booking cost
(define-read-only (calculate-cost (space-id uint) (duration uint))
  (match (get-space space-id)
    space
    (let (
      (hourly-rate (get hourly-rate space))
      (hours (if (> duration u0) (/ duration u6) u1)) ;; Convert blocks to hours (6 blocks = 1 hour)
    )
      (* hourly-rate hours)
    )
    u0
  )
)

;; Get member's booking history
(define-read-only (get-member-bookings (member-address principal) (limit uint))
  (match (map-get? member-booking-count { member-address: member-address })
    count-data
    (let (
      (total-count (get count count-data))
      (start-index (if (> total-count limit) (- total-count limit) u0))
    )
      ;; Return summary - in full implementation would return array
      {
        total-bookings: total-count,
        showing: limit
      }
    )
    { total-bookings: u0, showing: u0 }
  )
)

;; Get space utilization stats
(define-read-only (get-space-stats (space-id uint))
  (match (get-space space-id)
    space
    (some {
      space-id: space-id,
      total-bookings: (get total-bookings space),
      total-revenue: (get total-revenue space),
      is-available: (get is-available space),
      capacity: (get capacity space)
    })
    none
  )
)

;; Get contract statistics
(define-read-only (get-contract-stats)
  {
    total-spaces: (var-get total-spaces),
    total-bookings: (var-get total-bookings),
    total-revenue: (var-get total-revenue),
    next-space-id: (var-get next-space-id),
    next-booking-id: (var-get next-booking-id)
  }
)

;; Validate time parameters
(define-read-only (validate-booking-time (start-time uint) (end-time uint))
  (and 
    (> start-time stacks-block-height) ;; Start time must be in future
    (> end-time start-time) ;; End time must be after start time
    (>= start-time (+ stacks-block-height min-booking-advance)) ;; Minimum advance booking
    (<= (- end-time start-time) max-booking-duration) ;; Maximum duration check
  )
)

;; Public functions

;; Register a new space
(define-public (register-space 
  (name (string-ascii 50))
  (space-type (string-ascii 30))
  (capacity uint)
  (hourly-rate uint)
  (amenities (string-ascii 200))
  (location (string-ascii 100))
)
  (let (
    (space-id (var-get next-space-id))
  )
    ;; Only contract owner or authorized members can add spaces
    ;; In full implementation, would check DAO membership
    
    ;; Create space record
    (map-set spaces
      { space-id: space-id }
      {
        name: name,
        space-type: space-type,
        capacity: capacity,
        hourly-rate: hourly-rate,
        amenities: amenities,
        is-available: true,
        location: location,
        total-bookings: u0,
        total-revenue: u0,
        created-by: tx-sender,
        created-at: stacks-block-height
      }
    )
    
    ;; Update counters
    (var-set next-space-id (+ space-id u1))
    (var-set total-spaces (+ (var-get total-spaces) u1))
    
    (ok space-id)
  )
)

;; Book a space
(define-public (book-space 
  (space-id uint)
  (start-time uint)
  (end-time uint)
  (special-requests (string-ascii 200))
)
  (let (
    (booking-id (var-get next-booking-id))
    (duration (- end-time start-time))
    (cost (calculate-cost space-id duration))
  )
    ;; Validate space exists and is available
    (asserts! (is-some (get-space space-id)) err-space-not-found)
    (asserts! (check-availability space-id start-time end-time) err-space-unavailable)
    
    ;; Validate booking times
    (asserts! (validate-booking-time start-time end-time) err-invalid-time)
    
    ;; Check for booking conflicts
    (asserts! (is-none (map-get? space-bookings { space-id: space-id, time-slot: start-time })) err-booking-conflict)
    
    ;; Process payment (simplified - would integrate with payment system)
    (try! (stx-transfer? cost tx-sender contract-owner))
    
    ;; Create booking record
    (map-set bookings
      { booking-id: booking-id }
      {
        member-address: tx-sender,
        space-id: space-id,
        start-time: start-time,
        end-time: end-time,
        booking-date: stacks-block-height,
        status: status-active,
        total-cost: cost,
        payment-confirmed: true,
        special-requests: special-requests,
        created-at: stacks-block-height
      }
    )
    
    ;; Mark time slot as occupied
    (map-set space-bookings
      { space-id: space-id, time-slot: start-time }
      {
        booking-id: booking-id,
        is-occupied: true
      }
    )
    
    ;; Update member booking count
    (let (
      (current-count (default-to { count: u0 } (map-get? member-booking-count { member-address: tx-sender })))
      (new-count (+ (get count current-count) u1))
    )
      (map-set member-booking-count
        { member-address: tx-sender }
        { count: new-count }
      )
      
      ;; Add to member booking history
      (map-set member-bookings
        { member-address: tx-sender, booking-index: new-count }
        { booking-id: booking-id }
      )
    )
    
    ;; Update space statistics
    (match (get-space space-id)
      space
      (map-set spaces
        { space-id: space-id }
        (merge space {
          total-bookings: (+ (get total-bookings space) u1),
          total-revenue: (+ (get total-revenue space) cost)
        })
      )
      false
    )
    
    ;; Update contract totals
    (var-set next-booking-id (+ booking-id u1))
    (var-set total-bookings (+ (var-get total-bookings) u1))
    (var-set total-revenue (+ (var-get total-revenue) cost))
    
    ;; Update daily revenue tracking
    (let (
      (today stacks-block-height) ;; Simplified date calculation
      (daily-data (default-to { total-amount: u0, booking-count: u0 } (map-get? daily-revenue { date: today })))
    )
      (map-set daily-revenue
        { date: today }
        {
          total-amount: (+ (get total-amount daily-data) cost),
          booking-count: (+ (get booking-count daily-data) u1)
        }
      )
    )
    
    (ok booking-id)
  )
)

;; Cancel a booking
(define-public (cancel-booking (booking-id uint))
  (match (get-booking booking-id)
    booking
    (let (
      (space-id (get space-id booking))
      (start-time (get start-time booking))
      (refund-amount (/ (* (get total-cost booking) u90) u100)) ;; 90% refund
    )
      ;; Only booking owner can cancel
      (asserts! (is-eq tx-sender (get member-address booking)) err-not-authorized)
      
      ;; Check if booking can be cancelled (must be before cancellation deadline)
      (asserts! (>= start-time (+ stacks-block-height cancellation-deadline)) err-cannot-cancel)
      
      ;; Check if booking is still active
      (asserts! (is-eq (get status booking) status-active) err-booking-expired)
      
      ;; Update booking status
      (map-set bookings
        { booking-id: booking-id }
        (merge booking {
          status: status-cancelled
        })
      )
      
      ;; Free up the time slot
      (map-delete space-bookings { space-id: space-id, time-slot: start-time })
      
      ;; Process refund
      (try! (as-contract (stx-transfer? refund-amount contract-owner (get member-address booking))))
      
      ;; Update revenue tracking (subtract cancelled booking)
      (var-set total-revenue (- (var-get total-revenue) (get total-cost booking)))
      
      ;; Update space revenue
      (match (get-space space-id)
        space
        (map-set spaces
          { space-id: space-id }
          (merge space {
            total-revenue: (- (get total-revenue space) (get total-cost booking))
          })
        )
        false
      )
      
      (ok true)
    )
    err-booking-not-found
  )
)

;; Update space availability (admin function)
(define-public (update-space-availability (space-id uint) (is-available bool))
  (match (get-space space-id)
    space
    (begin
      ;; Check authorization (simplified - would check DAO membership)
      (asserts! (or (is-eq tx-sender contract-owner) (is-eq tx-sender (get created-by space))) err-not-authorized)
      
      (map-set spaces
        { space-id: space-id }
        (merge space { is-available: is-available })
      )
      
      (ok true)
    )
    err-space-not-found
  )
)

;; Update space details (admin function)
(define-public (update-space-details 
  (space-id uint)
  (hourly-rate uint)
  (amenities (string-ascii 200))
)
  (match (get-space space-id)
    space
    (begin
      ;; Check authorization
      (asserts! (or (is-eq tx-sender contract-owner) (is-eq tx-sender (get created-by space))) err-not-authorized)
      
      (map-set spaces
        { space-id: space-id }
        (merge space {
          hourly-rate: hourly-rate,
          amenities: amenities
        })
      )
      
      (ok true)
    )
    err-space-not-found
  )
)

;; Mark booking as completed (automated or manual)
(define-public (complete-booking (booking-id uint))
  (match (get-booking booking-id)
    booking
    (begin
      ;; Check if booking time has passed or owner is completing
      (asserts! (or 
        (> stacks-block-height (get end-time booking))
        (is-eq tx-sender (get member-address booking))
      ) err-not-authorized)
      
      ;; Update booking status
      (map-set bookings
        { booking-id: booking-id }
        (merge booking {
          status: status-completed
        })
      )
      
      ;; Free up the time slot
      (map-delete space-bookings { 
        space-id: (get space-id booking), 
        time-slot: (get start-time booking) 
      })
      
      (ok true)
    )
    err-booking-not-found
  )
)

;; Emergency function to mark booking as no-show (admin only)
(define-public (mark-no-show (booking-id uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (match (get-booking booking-id)
      booking
      (begin
        (map-set bookings
          { booking-id: booking-id }
          (merge booking {
            status: status-no-show
          })
        )
        
        ;; Free up the time slot
        (map-delete space-bookings { 
          space-id: (get space-id booking), 
          time-slot: (get start-time booking) 
        })
        
        (ok true)
      )
      err-booking-not-found
    )
  )
)

;; title: space-management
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

