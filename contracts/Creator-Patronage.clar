(define-constant contract-owner tx-sender)
(define-constant err-unauthorized (err u300))
(define-constant err-pool-not-found (err u301))
(define-constant err-insufficient-amount (err u302))
(define-constant err-pool-inactive (err u303))
(define-constant err-no-funds (err u304))
(define-constant err-below-minimum (err u305))

(define-map patronage-pools
  { creator: principal }
  {
    total-accumulated: uint,
    total-withdrawn: uint,
    patron-count: uint,
    minimum-contribution: uint,
    is-active: bool
  }
)

(define-map patron-contributions
  { creator: principal, patron: principal }
  { total-contributed: uint, contribution-count: uint }
)

(define-public (create-pool (minimum-contribution uint))
  (let
    (
      (existing-pool (map-get? patronage-pools { creator: tx-sender }))
    )
    (asserts! (is-none existing-pool) err-unauthorized)
    (map-set patronage-pools
      { creator: tx-sender }
      {
        total-accumulated: u0,
        total-withdrawn: u0,
        patron-count: u0,
        minimum-contribution: minimum-contribution,
        is-active: true
      }
    )
    (ok true)
  )
)

(define-public (contribute (creator principal) (amount uint))
  (let
    (
      (pool (unwrap! (map-get? patronage-pools { creator: creator }) err-pool-not-found))
      (patron-data (default-to { total-contributed: u0, contribution-count: u0 } 
                    (map-get? patron-contributions { creator: creator, patron: tx-sender })))
      (is-new-patron (is-eq (get total-contributed patron-data) u0))
    )
    (asserts! (get is-active pool) err-pool-inactive)
    (asserts! (>= amount (get minimum-contribution pool)) err-below-minimum)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (map-set patronage-pools
      { creator: creator }
      (merge pool {
        total-accumulated: (+ (get total-accumulated pool) amount),
        patron-count: (if is-new-patron (+ (get patron-count pool) u1) (get patron-count pool))
      })
    )
    (map-set patron-contributions
      { creator: creator, patron: tx-sender }
      {
        total-contributed: (+ (get total-contributed patron-data) amount),
        contribution-count: (+ (get contribution-count patron-data) u1)
      }
    )
    (ok amount)
  )
)

(define-public (withdraw-patronage)
  (let
    (
      (pool (unwrap! (map-get? patronage-pools { creator: tx-sender }) err-pool-not-found))
      (available-funds (- (get total-accumulated pool) (get total-withdrawn pool)))
    )
    (asserts! (> available-funds u0) err-no-funds)
    (try! (as-contract (stx-transfer? available-funds tx-sender tx-sender)))
    (map-set patronage-pools
      { creator: tx-sender }
      (merge pool { total-withdrawn: (+ (get total-withdrawn pool) available-funds) })
    )
    (ok available-funds)
  )
)

(define-public (toggle-pool-status)
  (let
    (
      (pool (unwrap! (map-get? patronage-pools { creator: tx-sender }) err-pool-not-found))
    )
    (map-set patronage-pools
      { creator: tx-sender }
      (merge pool { is-active: (not (get is-active pool)) })
    )
    (ok (not (get is-active pool)))
  )
)

(define-read-only (get-pool (creator principal))
  (map-get? patronage-pools { creator: creator })
)

(define-read-only (get-patron-stats (creator principal) (patron principal))
  (map-get? patron-contributions { creator: creator, patron: patron })
)

(define-read-only (get-available-funds (creator principal))
  (match (map-get? patronage-pools { creator: creator })
    pool (ok (- (get total-accumulated pool) (get total-withdrawn pool)))
    err-pool-not-found
  )
)
