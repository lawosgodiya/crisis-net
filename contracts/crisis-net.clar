;; CrisisNet - Disaster Impact Oracle
;; A decentralized system for collecting and verifying field data from disaster zones

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-registered (err u101))
(define-constant err-already-registered (err u102))
(define-constant err-insufficient-stake (err u103))
(define-constant err-invalid-report (err u104))
(define-constant err-report-not-found (err u105))
(define-constant err-already-verified (err u106))
(define-constant err-cannot-verify-own (err u107))
(define-constant err-invalid-severity (err u108))
(define-constant err-invalid-coordinates (err u109))
(define-constant err-already-voted (err u110))
(define-constant err-verification-closed (err u111))
(define-constant err-insufficient-reputation (err u112))
(define-constant err-invalid-disaster-type (err u113))
(define-constant err-report-expired (err u114))
(define-constant err-challenge-period-active (err u115))

;; Data Variables
(define-data-var report-counter uint u0)
(define-data-var validator-counter uint u0)
(define-data-var reporter-counter uint u0)
(define-data-var minimum-stake uint u1000)
(define-data-var minimum-validators uint u3)
(define-data-var verification-reward uint u50)
(define-data-var reporter-reward uint u100)
(define-data-var challenge-period uint u144) ;; ~24 hours in blocks
(define-data-var reputation-threshold uint u500)

;; Data Maps

;; Reporter registration and tracking
(define-map reporters
  principal
  {
    registered-at: uint,
    reputation: uint,
    total-reports: uint,
    verified-reports: uint,
    rejected-reports: uint,
    is-active: bool
  }
)

;; Validator registration and tracking
(define-map validators
  principal
  {
    registered-at: uint,
    stake-amount: uint,
    reputation: uint,
    total-verifications: uint,
    correct-verifications: uint,
    incorrect-verifications: uint,
    is-active: bool
  }
)

;; Disaster report storage
(define-map disaster-reports
  uint
  {
    reporter: principal,
    disaster-type: (string-ascii 20),
    latitude: int,
    longitude: int,
    severity: uint,
    casualties: uint,
    infrastructure-damage: uint,
    description: (string-utf8 500),
    timestamp: uint,
    block-height: uint,
    is-verified: bool,
    verification-count: uint,
    rejection-count: uint,
    total-votes: uint,
    verification-closed: bool,
    challenge-end: uint
  }
)

;; Verification votes tracking
(define-map verification-votes
  { report-id: uint, validator: principal }
  {
    vote: bool,
    voted-at: uint,
    stake-locked: uint
  }
)

;; Regional data aggregation
(define-map regional-severity
  { lat-zone: int, lon-zone: int }
  {
    total-reports: uint,
    average-severity: uint,
    last-updated: uint
  }
)

;; Disaster type statistics
(define-map disaster-statistics
  (string-ascii 20)
  {
    total-occurrences: uint,
    average-severity: uint,
    total-casualties: uint,
    last-occurrence: uint
  }
)

;; Read-only functions

;; Get reporter information
(define-read-only (get-reporter (reporter principal))
  (map-get? reporters reporter)
)

;; Get validator information
(define-read-only (get-validator (validator principal))
  (map-get? validators validator)
)

;; Get disaster report details
(define-read-only (get-report (report-id uint))
  (map-get? disaster-reports report-id)
)

;; Get verification vote for a specific validator on a report
(define-read-only (get-verification-vote (report-id uint) (validator principal))
  (map-get? verification-votes { report-id: report-id, validator: validator })
)

;; Get regional severity data
(define-read-only (get-regional-severity (lat-zone int) (lon-zone int))
  (map-get? regional-severity { lat-zone: lat-zone, lon-zone: lon-zone })
)

;; Get disaster type statistics
(define-read-only (get-disaster-statistics (disaster-type (string-ascii 20)))
  (map-get? disaster-statistics disaster-type)
)

;; Get current report counter
(define-read-only (get-report-counter)
  (ok (var-get report-counter))
)

;; Get minimum stake requirement
(define-read-only (get-minimum-stake)
  (ok (var-get minimum-stake))
)

;; Get minimum validators required
(define-read-only (get-minimum-validators)
  (ok (var-get minimum-validators))
)

;; Check if address is registered reporter
(define-read-only (is-registered-reporter (address principal))
  (match (map-get? reporters address)
    reporter (ok (get is-active reporter))
    (ok false)
  )
)

;; Check if address is registered validator
(define-read-only (is-registered-validator (address principal))
  (match (map-get? validators address)
    validator (ok (get is-active validator))
    (ok false)
  )
)

;; Calculate reporter success rate
(define-read-only (get-reporter-success-rate (reporter principal))
  (match (map-get? reporters reporter)
    reporter-data
      (let
        (
          (total (get total-reports reporter-data))
          (verified (get verified-reports reporter-data))
        )
        (if (> total u0)
          (ok (/ (* verified u100) total))
          (ok u0)
        )
      )
    (ok u0)
  )
)

;; Calculate validator accuracy rate
(define-read-only (get-validator-accuracy (validator principal))
  (match (map-get? validators validator)
    validator-data
      (let
        (
          (total (get total-verifications validator-data))
          (correct (get correct-verifications validator-data))
        )
        (if (> total u0)
          (ok (/ (* correct u100) total))
          (ok u0)
        )
      )
    (ok u0)
  )
)

;; Public functions

;; Register as a reporter
(define-public (register-reporter)
  (let
    (
      (sender tx-sender)
      (existing-reporter (map-get? reporters sender))
    )
    (asserts! (is-none existing-reporter) err-already-registered)
    (map-set reporters sender
      {
        registered-at: stacks-block-height,
        reputation: u1000,
        total-reports: u0,
        verified-reports: u0,
        rejected-reports: u0,
        is-active: true
      }
    )
    (var-set reporter-counter (+ (var-get reporter-counter) u1))
    (ok true)
  )
)

;; Register as a validator with stake
(define-public (register-validator (stake-amount uint))
  (let
    (
      (sender tx-sender)
      (existing-validator (map-get? validators sender))
      (min-stake (var-get minimum-stake))
    )
    (asserts! (is-none existing-validator) err-already-registered)
    (asserts! (>= stake-amount min-stake) err-insufficient-stake)
    (map-set validators sender
      {
        registered-at: stacks-block-height,
        stake-amount: stake-amount,
        reputation: u1000,
        total-verifications: u0,
        correct-verifications: u0,
        incorrect-verifications: u0,
        is-active: true
      }
    )
    (var-set validator-counter (+ (var-get validator-counter) u1))
    (ok true)
  )
)

;; Submit a disaster report
(define-public (submit-report 
    (disaster-type (string-ascii 20))
    (latitude int)
    (longitude int)
    (severity uint)
    (casualties uint)
    (infrastructure-damage uint)
    (description (string-utf8 500))
  )
  (let
    (
      (sender tx-sender)
      (reporter-data (unwrap! (map-get? reporters sender) err-not-registered))
      (new-report-id (+ (var-get report-counter) u1))
      (challenge-end-block (+ stacks-block-height (var-get challenge-period)))
    )
    (asserts! (get is-active reporter-data) err-not-registered)
    (asserts! (<= severity u100) err-invalid-severity)
    (asserts! (and (>= latitude (- 90000000)) (<= latitude 90000000)) err-invalid-coordinates)
    (asserts! (and (>= longitude (- 180000000)) (<= longitude 180000000)) err-invalid-coordinates)
    
    (map-set disaster-reports new-report-id
      {
        reporter: sender,
        disaster-type: disaster-type,
        latitude: latitude,
        longitude: longitude,
        severity: severity,
        casualties: casualties,
        infrastructure-damage: infrastructure-damage,
        description: description,
        timestamp: stacks-block-height,
        block-height: stacks-block-height,
        is-verified: false,
        verification-count: u0,
        rejection-count: u0,
        total-votes: u0,
        verification-closed: false,
        challenge-end: challenge-end-block
      }
    )
    
    (map-set reporters sender
      (merge reporter-data { total-reports: (+ (get total-reports reporter-data) u1) })
    )
    
    (var-set report-counter new-report-id)
    (ok new-report-id)
  )
)

;; Validator submits verification vote
(define-public (verify-report (report-id uint) (vote bool))
  (let
    (
      (sender tx-sender)
      (validator-data (unwrap! (map-get? validators sender) err-not-registered))
      (report (unwrap! (map-get? disaster-reports report-id) err-report-not-found))
      (existing-vote (map-get? verification-votes { report-id: report-id, validator: sender }))
    )
    (asserts! (get is-active validator-data) err-not-registered)
    (asserts! (not (is-eq sender (get reporter report))) err-cannot-verify-own)
    (asserts! (not (get verification-closed report)) err-verification-closed)
    (asserts! (is-none existing-vote) err-already-voted)
    
    (map-set verification-votes { report-id: report-id, validator: sender }
      {
        vote: vote,
        voted-at: stacks-block-height,
        stake-locked: (get stake-amount validator-data)
      }
    )
    
    (let
      (
        (new-verification-count (if vote (+ (get verification-count report) u1) (get verification-count report)))
        (new-rejection-count (if vote (get rejection-count report) (+ (get rejection-count report) u1)))
        (new-total-votes (+ (get total-votes report) u1))
      )
      (map-set disaster-reports report-id
        (merge report {
          verification-count: new-verification-count,
          rejection-count: new-rejection-count,
          total-votes: new-total-votes
        })
      )
      
      (map-set validators sender
        (merge validator-data { total-verifications: (+ (get total-verifications validator-data) u1) })
      )
      
      (ok true)
    )
  )
)

;; Finalize report verification after minimum votes reached
(define-public (finalize-verification (report-id uint))
  (let
    (
      (report (unwrap! (map-get? disaster-reports report-id) err-report-not-found))
      (min-validators (var-get minimum-validators))
      (reporter (get reporter report))
      (reporter-data (unwrap! (map-get? reporters reporter) err-not-registered))
    )
    (asserts! (not (get verification-closed report)) err-already-verified)
    (asserts! (>= (get total-votes report) min-validators) err-invalid-report)
    (asserts! (>= stacks-block-height (get challenge-end report)) err-challenge-period-active)
    
    (let
      (
        (is-approved (> (get verification-count report) (get rejection-count report)))
      )
      (map-set disaster-reports report-id
        (merge report {
          is-verified: is-approved,
          verification-closed: true
        })
      )
      
      (if is-approved
        (begin
          (map-set reporters reporter
            (merge reporter-data {
              verified-reports: (+ (get verified-reports reporter-data) u1),
              reputation: (+ (get reputation reporter-data) u50)
            })
          )
          (unwrap-panic (update-regional-severity 
            (get latitude report) 
            (get longitude report) 
            (get severity report)
          ))
          (unwrap-panic (update-disaster-statistics 
            (get disaster-type report)
            (get severity report)
            (get casualties report)
          ))
        )
        (map-set reporters reporter
          (merge reporter-data {
            rejected-reports: (+ (get rejected-reports reporter-data) u1),
            reputation: (if (>= (get reputation reporter-data) u30)
              (- (get reputation reporter-data) u30)
              u0
            )
          })
        )
      )
      
      (ok is-approved)
    )
  )
)

;; Update regional severity aggregation
(define-private (update-regional-severity (latitude int) (longitude int) (severity uint))
  (let
    (
      (lat-zone (/ latitude 1000000))
      (lon-zone (/ longitude 1000000))
      (existing-data (map-get? regional-severity { lat-zone: lat-zone, lon-zone: lon-zone }))
    )
    (match existing-data
      region-data
        (let
          (
            (new-total (+ (get total-reports region-data) u1))
            (current-avg (get average-severity region-data))
            (new-avg (/ (+ (* current-avg (get total-reports region-data)) severity) new-total))
          )
          (map-set regional-severity { lat-zone: lat-zone, lon-zone: lon-zone }
            {
              total-reports: new-total,
              average-severity: new-avg,
              last-updated: stacks-block-height
            }
          )
        )
      (map-set regional-severity { lat-zone: lat-zone, lon-zone: lon-zone }
        {
          total-reports: u1,
          average-severity: severity,
          last-updated: stacks-block-height
        }
      )
    )
    (ok true)
  )
)

;; Update disaster type statistics
(define-private (update-disaster-statistics 
    (disaster-type (string-ascii 20))
    (severity uint)
    (casualties uint)
  )
  (let
    (
      (existing-stats (map-get? disaster-statistics disaster-type))
    )
    (match existing-stats
      stats
        (let
          (
            (new-total (+ (get total-occurrences stats) u1))
            (current-avg (get average-severity stats))
            (new-avg (/ (+ (* current-avg (get total-occurrences stats)) severity) new-total))
            (new-casualties (+ (get total-casualties stats) casualties))
          )
          (map-set disaster-statistics disaster-type
            {
              total-occurrences: new-total,
              average-severity: new-avg,
              total-casualties: new-casualties,
              last-occurrence: stacks-block-height
            }
          )
        )
      (map-set disaster-statistics disaster-type
        {
          total-occurrences: u1,
          average-severity: severity,
          total-casualties: casualties,
          last-occurrence: stacks-block-height
        }
      )
    )
    (ok true)
  )
)

;; Deactivate reporter account
(define-public (deactivate-reporter)
  (let
    (
      (sender tx-sender)
      (reporter-data (unwrap! (map-get? reporters sender) err-not-registered))
    )
    (map-set reporters sender
      (merge reporter-data { is-active: false })
    )
    (ok true)
  )
)

;; Deactivate validator account
(define-public (deactivate-validator)
  (let
    (
      (sender tx-sender)
      (validator-data (unwrap! (map-get? validators sender) err-not-registered))
    )
    (map-set validators sender
      (merge validator-data { is-active: false })
    )
    (ok true)
  )
)

;; Reactivate reporter account
(define-public (reactivate-reporter)
  (let
    (
      (sender tx-sender)
      (reporter-data (unwrap! (map-get? reporters sender) err-not-registered))
    )
    (asserts! (>= (get reputation reporter-data) (var-get reputation-threshold)) err-insufficient-reputation)
    (map-set reporters sender
      (merge reporter-data { is-active: true })
    )
    (ok true)
  )
)

;; Reactivate validator account
(define-public (reactivate-validator)
  (let
    (
      (sender tx-sender)
      (validator-data (unwrap! (map-get? validators sender) err-not-registered))
    )
    (asserts! (>= (get reputation validator-data) (var-get reputation-threshold)) err-insufficient-reputation)
    (map-set validators sender
      (merge validator-data { is-active: true })
    )
    (ok true)
  )
)

;; Admin functions

;; Update minimum stake requirement (owner only)
(define-public (set-minimum-stake (new-stake uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set minimum-stake new-stake)
    (ok true)
  )
)

;; Update minimum validators required (owner only)
(define-public (set-minimum-validators (new-minimum uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> new-minimum u0) err-invalid-report)
    (var-set minimum-validators new-minimum)
    (ok true)
  )
)

;; Update verification reward amount (owner only)
(define-public (set-verification-reward (new-reward uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set verification-reward new-reward)
    (ok true)
  )
)

;; Update reporter reward amount (owner only)
(define-public (set-reporter-reward (new-reward uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set reporter-reward new-reward)
    (ok true)
  )
)

;; Update challenge period duration (owner only)
(define-public (set-challenge-period (new-period uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set challenge-period new-period)
    (ok true)
  )
)

;; Update reputation threshold (owner only)
(define-public (set-reputation-threshold (new-threshold uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set reputation-threshold new-threshold)
    (ok true)
  )
)

