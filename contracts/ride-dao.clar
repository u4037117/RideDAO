;; RideDAO - Decentralized Autonomous Organization for Ride Sharing
;; A comprehensive smart contract that manages a decentralized ride-sharing network
;; with DAO governance, driver registration, ride management, and economic incentives.

;; ===== CONSTANTS =====

(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u401))
(define-constant ERR_INVALID_AMOUNT (err u402))
(define-constant ERR_INSUFFICIENT_FUNDS (err u403))
(define-constant ERR_NOT_FOUND (err u404))
(define-constant ERR_ALREADY_EXISTS (err u405))
(define-constant ERR_INVALID_STATUS (err u406))
(define-constant ERR_EXPIRED (err u407))
(define-constant ERR_ALREADY_VOTED (err u408))
(define-constant ERR_PROPOSAL_NOT_ACTIVE (err u409))
(define-constant ERR_INSUFFICIENT_STAKE (err u410))

;; Economic parameters
(define-constant MINIMUM_DRIVER_STAKE u1000000000) ;; 1000 STX in microSTX
(define-constant PLATFORM_FEE_PERCENT u10) ;; 10% platform fee
(define-constant BASE_FARE u500000) ;; 0.5 STX in microSTX
(define-constant PER_KM_RATE u100000) ;; 0.1 STX per km
(define-constant PER_MINUTE_RATE u50000) ;; 0.05 STX per minute
(define-constant VOTING_PERIOD u1440) ;; ~10 days in blocks
(define-constant MIN_VOTING_POWER u100000000) ;; 100 STX minimum for voting

;; ===== DATA VARIABLES =====

(define-data-var next-ride-id uint u1)
(define-data-var next-proposal-id uint u1)
(define-data-var dao-treasury uint u0)
(define-data-var total-drivers uint u0)
(define-data-var total-rides uint u0)
(define-data-var contract-paused bool false)

;; ===== DATA MAPS =====

;; Driver information
(define-map drivers
  { driver: principal }
  {
    registered: bool,
    stake-amount: uint,
    total-rides: uint,
    rating: uint, ;; Rating * 100 (e.g., 450 = 4.5 stars)
    total-earnings: uint,
    available: bool,
    location-lat: int,
    location-lng: int,
    registration-block: uint
  }
)

;; Rider information and reputation
(define-map riders
  { rider: principal }
  {
    total-rides: uint,
    rating: uint, ;; Rating * 100
    total-spent: uint,
    registration-block: uint
  }
)

;; Ride information
(define-map rides
  { ride-id: uint }
  {
    rider: principal,
    driver: (optional principal),
    pickup-lat: int,
    pickup-lng: int,
    destination-lat: int,
    destination-lng: int,
    distance-km: uint,
    estimated-minutes: uint,
    fare: uint,
    status: (string-ascii 20), ;; "requested", "accepted", "in-progress", "completed", "cancelled"
    created-block: uint,
    completed-block: (optional uint),
    rider-rating: (optional uint),
    driver-rating: (optional uint)
  }
)

;; DAO Governance
(define-map proposals
  { proposal-id: uint }
  {
    proposer: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    parameter: (string-ascii 50),
    new-value: uint,
    votes-for: uint,
    votes-against: uint,
    created-block: uint,
    executed: bool,
    voting-ends: uint
  }
)

;; Track who has voted on which proposals
(define-map votes
  { proposal-id: uint, voter: principal }
  { vote: bool, power: uint }
)

;; DAO membership and voting power
(define-map dao-members
  { member: principal }
  { voting-power: uint, joined-block: uint }
)

;; ===== PRIVATE FUNCTIONS =====

(define-private (calculate-fare (distance-km uint) (estimated-minutes uint))
  (+ BASE_FARE 
     (* distance-km PER_KM_RATE)
     (* estimated-minutes PER_MINUTE_RATE))
)

(define-private (calculate-platform-fee (fare uint))
  (/ (* fare PLATFORM_FEE_PERCENT) u100)
)

(define-private (update-driver-rating (driver principal) (new-rating uint))
  (let ((current-data (unwrap-panic (map-get? drivers { driver: driver }))))
    (let ((current-rating (get rating current-data))
          (driver-total-rides (get total-rides current-data)))
      (let ((updated-rating (if (is-eq driver-total-rides u0)
                              new-rating
                              (/ (+ (* current-rating driver-total-rides) new-rating)
                                 (+ driver-total-rides u1)))))
        (map-set drivers { driver: driver }
          (merge current-data { rating: updated-rating }))
        (ok updated-rating)))))

(define-private (update-rider-rating (rider principal) (new-rating uint))
  (let ((current-data (default-to 
                        { total-rides: u0, rating: u0, total-spent: u0, registration-block: u0 }
                        (map-get? riders { rider: rider }))))
    (let ((current-rating (get rating current-data))
          (rider-total-rides (get total-rides current-data)))
      (let ((updated-rating (if (is-eq rider-total-rides u0)
                              new-rating
                              (/ (+ (* current-rating rider-total-rides) new-rating)
                                 (+ rider-total-rides u1)))))
        (map-set riders { rider: rider }
          (merge current-data { rating: updated-rating }))
        (ok updated-rating)))))

(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT_OWNER)
)

(define-private (get-voting-power (member principal))
  (default-to u0 (get voting-power (map-get? dao-members { member: member })))
)

;; ===== PUBLIC FUNCTIONS =====

;; Driver Management
(define-public (register-driver (location-lat int) (location-lng int))
  (let ((current-stake (stx-get-balance tx-sender)))
    (asserts! (not (var-get contract-paused)) ERR_NOT_AUTHORIZED)
    (asserts! (>= current-stake MINIMUM_DRIVER_STAKE) ERR_INSUFFICIENT_STAKE)
    (asserts! (is-none (map-get? drivers { driver: tx-sender })) ERR_ALREADY_EXISTS)
    
    ;; Transfer stake to contract
    (try! (stx-transfer? MINIMUM_DRIVER_STAKE tx-sender (as-contract tx-sender)))
    
    ;; Register driver
    (map-set drivers { driver: tx-sender }
      {
        registered: true,
        stake-amount: MINIMUM_DRIVER_STAKE,
        total-rides: u0,
        rating: u500, ;; Default 5.0 rating
        total-earnings: u0,
        available: true,
        location-lat: location-lat,
        location-lng: location-lng,
        registration-block: stacks-block-height
      })
    
    ;; Add to DAO membership
    (map-set dao-members { member: tx-sender }
      { voting-power: MINIMUM_DRIVER_STAKE, joined-block: stacks-block-height })
    
    ;; Update counters
    (var-set total-drivers (+ (var-get total-drivers) u1))
    
    (ok true)))

(define-public (update-driver-availability (available bool))
  (let ((driver-data (unwrap! (map-get? drivers { driver: tx-sender }) ERR_NOT_FOUND)))
    (asserts! (get registered driver-data) ERR_NOT_AUTHORIZED)
    
    (map-set drivers { driver: tx-sender }
      (merge driver-data { available: available }))
    
    (ok true)))

(define-public (update-driver-location (lat int) (lng int))
  (let ((driver-data (unwrap! (map-get? drivers { driver: tx-sender }) ERR_NOT_FOUND)))
    (asserts! (get registered driver-data) ERR_NOT_AUTHORIZED)
    
    (map-set drivers { driver: tx-sender }
      (merge driver-data { location-lat: lat, location-lng: lng }))
    
    (ok true)))

;; Ride Management
(define-public (request-ride (pickup-lat int) (pickup-lng int) 
                           (destination-lat int) (destination-lng int)
                           (distance-km uint) (estimated-minutes uint))
  (let ((ride-id (var-get next-ride-id))
        (fare (calculate-fare distance-km estimated-minutes)))
    
    (asserts! (not (var-get contract-paused)) ERR_NOT_AUTHORIZED)
    (asserts! (> distance-km u0) ERR_INVALID_AMOUNT)
    (asserts! (> estimated-minutes u0) ERR_INVALID_AMOUNT)
    (asserts! (>= (stx-get-balance tx-sender) fare) ERR_INSUFFICIENT_FUNDS)
    
    ;; Create ride request
    (map-set rides { ride-id: ride-id }
      {
        rider: tx-sender,
        driver: none,
        pickup-lat: pickup-lat,
        pickup-lng: pickup-lng,
        destination-lat: destination-lat,
        destination-lng: destination-lng,
        distance-km: distance-km,
        estimated-minutes: estimated-minutes,
        fare: fare,
        status: "requested",
        created-block: stacks-block-height,
        completed-block: none,
        rider-rating: none,
        driver-rating: none
      })
    
    ;; Update rider info
    (let ((rider-data (default-to 
                        { total-rides: u0, rating: u0, total-spent: u0, registration-block: stacks-block-height }
                        (map-get? riders { rider: tx-sender }))))
      (map-set riders { rider: tx-sender }
        (merge rider-data { total-spent: (+ (get total-spent rider-data) fare) })))
    
    ;; Update counters
    (var-set next-ride-id (+ ride-id u1))
    (var-set total-rides (+ (var-get total-rides) u1))
    
    (ok ride-id)))

(define-public (accept-ride (ride-id uint))
  (let ((ride-data (unwrap! (map-get? rides { ride-id: ride-id }) ERR_NOT_FOUND))
        (driver-data (unwrap! (map-get? drivers { driver: tx-sender }) ERR_NOT_FOUND)))
    
    (asserts! (get registered driver-data) ERR_NOT_AUTHORIZED)
    (asserts! (get available driver-data) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get status ride-data) "requested") ERR_INVALID_STATUS)
    (asserts! (is-none (get driver ride-data)) ERR_INVALID_STATUS)
    
    ;; Update ride with driver
    (map-set rides { ride-id: ride-id }
      (merge ride-data { driver: (some tx-sender), status: "accepted" }))
    
    ;; Set driver as unavailable
    (map-set drivers { driver: tx-sender }
      (merge driver-data { available: false }))
    
    (ok true)))

(define-public (start-ride (ride-id uint))
  (let ((ride-data (unwrap! (map-get? rides { ride-id: ride-id }) ERR_NOT_FOUND)))
    (asserts! (is-eq (some tx-sender) (get driver ride-data)) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get status ride-data) "accepted") ERR_INVALID_STATUS)
    
    (map-set rides { ride-id: ride-id }
      (merge ride-data { status: "in-progress" }))
    
    (ok true)))

(define-public (complete-ride (ride-id uint) (rider-rating uint))
  (let ((ride-data (unwrap! (map-get? rides { ride-id: ride-id }) ERR_NOT_FOUND))
        (driver-data (unwrap! (map-get? drivers { driver: tx-sender }) ERR_NOT_FOUND)))
    
    (asserts! (is-eq (some tx-sender) (get driver ride-data)) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get status ride-data) "in-progress") ERR_INVALID_STATUS)
    (asserts! (and (>= rider-rating u100) (<= rider-rating u500)) ERR_INVALID_AMOUNT)
    
    (let ((fare (get fare ride-data))
          (platform-fee (calculate-platform-fee fare))
          (driver-payment (- fare platform-fee))
          (rider (get rider ride-data)))
      
      ;; Transfer payment from rider to driver (rider already approved the amount)
      (try! (stx-transfer? driver-payment rider tx-sender))
      
      ;; Transfer platform fee to DAO treasury
      (try! (stx-transfer? platform-fee rider (as-contract tx-sender)))
      (var-set dao-treasury (+ (var-get dao-treasury) platform-fee))
      
      ;; Update ride status
      (map-set rides { ride-id: ride-id }
        (merge ride-data { 
          status: "completed", 
          completed-block: (some stacks-block-height),
          rider-rating: (some rider-rating)
        }))
      
      ;; Update driver stats
      (map-set drivers { driver: tx-sender }
        (merge driver-data { 
          total-rides: (+ (get total-rides driver-data) u1),
          total-earnings: (+ (get total-earnings driver-data) driver-payment),
          available: true
        }))
      
      ;; Update rider rating
      (unwrap-panic (update-rider-rating rider rider-rating))
      
      (ok true))))

(define-public (rate-driver (ride-id uint) (driver-rating uint))
  (let ((ride-data (unwrap! (map-get? rides { ride-id: ride-id }) ERR_NOT_FOUND)))
    (asserts! (is-eq tx-sender (get rider ride-data)) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get status ride-data) "completed") ERR_INVALID_STATUS)
    (asserts! (is-none (get driver-rating ride-data)) ERR_ALREADY_EXISTS)
    (asserts! (and (>= driver-rating u100) (<= driver-rating u500)) ERR_INVALID_AMOUNT)
    
    (let ((driver (unwrap! (get driver ride-data) ERR_NOT_FOUND)))
      ;; Update ride with driver rating
      (map-set rides { ride-id: ride-id }
        (merge ride-data { driver-rating: (some driver-rating) }))
      
      ;; Update driver rating
      (unwrap-panic (update-driver-rating driver driver-rating))
      
      (ok true))))

;; DAO Governance Functions
(define-public (create-proposal (title (string-ascii 100)) 
                              (description (string-ascii 500))
                              (parameter (string-ascii 50))
                              (new-value uint))
  (let ((proposal-id (var-get next-proposal-id))
        (voting-power (get-voting-power tx-sender)))
    
    (asserts! (>= voting-power MIN_VOTING_POWER) ERR_NOT_AUTHORIZED)
    
    (map-set proposals { proposal-id: proposal-id }
      {
        proposer: tx-sender,
        title: title,
        description: description,
        parameter: parameter,
        new-value: new-value,
        votes-for: u0,
        votes-against: u0,
        created-block: stacks-block-height,
        executed: false,
        voting-ends: (+ stacks-block-height VOTING_PERIOD)
      })
    
    (var-set next-proposal-id (+ proposal-id u1))
    (ok proposal-id)))

(define-public (vote-on-proposal (proposal-id uint) (vote bool))
  (let ((proposal-data (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR_NOT_FOUND))
        (voting-power (get-voting-power tx-sender)))
    
    (asserts! (>= voting-power MIN_VOTING_POWER) ERR_NOT_AUTHORIZED)
    (asserts! (<= stacks-block-height (get voting-ends proposal-data)) ERR_EXPIRED)
    (asserts! (not (get executed proposal-data)) ERR_PROPOSAL_NOT_ACTIVE)
    (asserts! (is-none (map-get? votes { proposal-id: proposal-id, voter: tx-sender })) ERR_ALREADY_VOTED)
    
    ;; Record the vote
    (map-set votes { proposal-id: proposal-id, voter: tx-sender }
      { vote: vote, power: voting-power })
    
    ;; Update proposal vote counts
    (if vote
      (map-set proposals { proposal-id: proposal-id }
        (merge proposal-data { votes-for: (+ (get votes-for proposal-data) voting-power) }))
      (map-set proposals { proposal-id: proposal-id }
        (merge proposal-data { votes-against: (+ (get votes-against proposal-data) voting-power) })))
    
    (ok true)))

;; Emergency Functions (Owner only)
(define-public (pause-contract)
  (begin
    (asserts! (is-contract-owner) ERR_NOT_AUTHORIZED)
    (var-set contract-paused true)
    (ok true)))

(define-public (unpause-contract)
  (begin
    (asserts! (is-contract-owner) ERR_NOT_AUTHORIZED)
    (var-set contract-paused false)
    (ok true)))

;; ===== READ-ONLY FUNCTIONS =====

(define-read-only (get-driver-info (driver principal))
  (map-get? drivers { driver: driver }))

(define-read-only (get-rider-info (rider principal))
  (map-get? riders { rider: rider }))

(define-read-only (get-ride-info (ride-id uint))
  (map-get? rides { ride-id: ride-id }))

(define-read-only (get-proposal-info (proposal-id uint))
  (map-get? proposals { proposal-id: proposal-id }))

(define-read-only (get-dao-member-info (member principal))
  (map-get? dao-members { member: member }))

(define-read-only (get-contract-stats)
  {
    total-drivers: (var-get total-drivers),
    total-rides: (var-get total-rides),
    dao-treasury: (var-get dao-treasury),
    contract-paused: (var-get contract-paused)
  })

(define-read-only (calculate-ride-fare (distance-km uint) (estimated-minutes uint))
  (calculate-fare distance-km estimated-minutes))

(define-read-only (get-platform-parameters)
  {
    minimum-driver-stake: MINIMUM_DRIVER_STAKE,
    platform-fee-percent: PLATFORM_FEE_PERCENT,
    base-fare: BASE_FARE,
    per-km-rate: PER_KM_RATE,
    per-minute-rate: PER_MINUTE_RATE,
    voting-period: VOTING_PERIOD,
    min-voting-power: MIN_VOTING_POWER
  })

