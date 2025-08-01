(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-verified (err u200))
(define-constant err-insufficient-reputation (err u201))
(define-constant err-already-verified (err u202))

(define-map creator-profiles
  { creator: principal }
  {
    is-verified: bool,
    reputation-score: uint,
    total-artworks: uint,
    total-revenue: uint,
    verification-tier: uint
  }
)

(define-map verification-achievements
  { creator: principal, achievement-type: uint }
  { unlocked: bool, unlock-block: uint }
)

(define-public (verify-creator (creator principal))
  (let
    (
      (profile (default-to { is-verified: false, reputation-score: u0, total-artworks: u0, total-revenue: u0, verification-tier: u0 } 
                (map-get? creator-profiles { creator: creator })))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (not (get is-verified profile)) err-already-verified)
    (map-set creator-profiles
      { creator: creator }
      (merge profile { is-verified: true, verification-tier: u1 })
    )
    (ok true)
  )
)

(define-public (update-creator-stats (creator principal) (artwork-price uint))
  (let
    (
      (profile (default-to { is-verified: false, reputation-score: u0, total-artworks: u0, total-revenue: u0, verification-tier: u0 } 
                (map-get? creator-profiles { creator: creator })))
      (new-artworks (+ (get total-artworks profile) u1))
      (new-revenue (+ (get total-revenue profile) artwork-price))
      (reputation-points (+ (get reputation-score profile) (calculate-reputation-points artwork-price)))
    )
    (map-set creator-profiles
      { creator: creator }
      (merge profile {
        total-artworks: new-artworks,
        total-revenue: new-revenue,
        reputation-score: reputation-points
      })
    )
    (check-achievements creator new-artworks new-revenue)
    (ok true)
  )
)

(define-private (calculate-reputation-points (sale-price uint))
  (if (>= sale-price u5000000) u100
    (if (>= sale-price u1000000) u50
      (if (>= sale-price u500000) u25 u10)
    )
  )
)

(define-private (check-achievements (creator principal) (artworks uint) (revenue uint))
  (begin
    (if (and (>= artworks u10) (is-none (map-get? verification-achievements { creator: creator, achievement-type: u1 })))
      (map-set verification-achievements { creator: creator, achievement-type: u1 } { unlocked: true, unlock-block: stacks-block-height })
      false
    )
    (if (and (>= revenue u50000000) (is-none (map-get? verification-achievements { creator: creator, achievement-type: u2 })))
      (map-set verification-achievements { creator: creator, achievement-type: u2 } { unlocked: true, unlock-block: stacks-block-height })
      false
    )
    true
  )
)

(define-read-only (get-creator-profile (creator principal))
  (map-get? creator-profiles { creator: creator })
)

(define-read-only (get-achievement (creator principal) (achievement-type uint))
  (map-get? verification-achievements { creator: creator, achievement-type: achievement-type })
)

(define-read-only (is-verified-creator (creator principal))
  (match (map-get? creator-profiles { creator: creator })
    profile (get is-verified profile)
    false
  )
)