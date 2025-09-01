(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-tier (err u103))
(define-constant err-insufficient-funds (err u104))
(define-constant err-already-subscribed (err u105))
(define-constant err-subscription-expired (err u106))

(define-data-var platform-fee-percentage uint u250)
(define-data-var blocks-per-month uint u4320)

(define-map subscription-tiers
  { creator: principal, tier: uint }
  {
    price: uint,
    duration: uint,
    benefits: (string-ascii 200),
    is-active: bool
  }
)

(define-map active-subscriptions
  { subscriber: principal, creator: principal }
  {
    tier: uint,
    start-block: uint,
    end-block: uint,
    auto-renew: bool
  }
)

(define-map creator-earnings
  { creator: principal }
  { total-earned: uint, withdrawable: uint }
)

(define-public (create-tier (tier uint) (price uint) (duration uint) (benefits (string-ascii 200)))
  (begin
    (asserts! (and (>= tier u1) (<= tier u3)) err-invalid-tier)
    (asserts! (> price u0) err-invalid-tier)
    (asserts! (> duration u0) err-invalid-tier)
    (map-set subscription-tiers
      { creator: tx-sender, tier: tier }
      {
        price: price,
        duration: (* duration (var-get blocks-per-month)),
        benefits: benefits,
        is-active: true
      }
    )
    (ok true)
  )
)

(define-public (subscribe (creator principal) (tier uint))
  (let
    (
      (tier-data (unwrap! (map-get? subscription-tiers { creator: creator, tier: tier }) err-not-found))
      (price (get price tier-data))
      (duration (get duration tier-data))
      (platform-fee (/ (* price (var-get platform-fee-percentage)) u10000))
      (creator-amount (- price platform-fee))
      (end-block (+ stacks-block-height duration))
    )
    (asserts! (get is-active tier-data) err-not-found)
    (asserts! (not (is-eq tx-sender creator)) err-unauthorized)
    (try! (stx-transfer? price tx-sender (as-contract tx-sender)))
    (try! (as-contract (stx-transfer? creator-amount tx-sender creator)))
    (try! (as-contract (stx-transfer? platform-fee tx-sender contract-owner)))
    (map-set active-subscriptions
      { subscriber: tx-sender, creator: creator }
      {
        tier: tier,
        start-block: stacks-block-height,
        end-block: end-block,
        auto-renew: false
      }
    )
    (update-creator-earnings creator creator-amount)
    (ok true)
  )
)

(define-public (toggle-auto-renew (creator principal))
  (let
    (
      (subscription (unwrap! (map-get? active-subscriptions { subscriber: tx-sender, creator: creator }) err-not-found))
    )
    (map-set active-subscriptions
      { subscriber: tx-sender, creator: creator }
      (merge subscription { auto-renew: (not (get auto-renew subscription)) })
    )
    (ok true)
  )
)

(define-private (update-creator-earnings (creator principal) (amount uint))
  (let
    (
      (current-earnings (default-to { total-earned: u0, withdrawable: u0 } (map-get? creator-earnings { creator: creator })))
    )
    (begin
      (map-set creator-earnings
        { creator: creator }
        {
          total-earned: (+ (get total-earned current-earnings) amount),
          withdrawable: (+ (get withdrawable current-earnings) amount)
        }
      )
      true
    )
  )
)

(define-public (withdraw-earnings)
  (let
    (
      (earnings (unwrap! (map-get? creator-earnings { creator: tx-sender }) err-not-found))
      (amount (get withdrawable earnings))
    )
    (asserts! (> amount u0) err-insufficient-funds)
    (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
    (map-set creator-earnings
      { creator: tx-sender }
      (merge earnings { withdrawable: u0 })
    )
    (ok amount)
  )
)

(define-read-only (is-active-subscriber (subscriber principal) (creator principal))
  (match (map-get? active-subscriptions { subscriber: subscriber, creator: creator })
    subscription (>= (get end-block subscription) stacks-block-height)
    false
  )
)

(define-read-only (get-subscription (subscriber principal) (creator principal))
  (map-get? active-subscriptions { subscriber: subscriber, creator: creator })
)

(define-read-only (get-tier (creator principal) (tier uint))
  (map-get? subscription-tiers { creator: creator, tier: tier })
)

(define-read-only (get-creator-earnings (creator principal))
  (default-to { total-earned: u0, withdrawable: u0 } (map-get? creator-earnings { creator: creator }))
)
