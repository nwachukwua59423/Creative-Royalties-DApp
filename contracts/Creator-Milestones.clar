(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u400))
(define-constant err-milestone-not-found (err u401))
(define-constant err-milestone-exists (err u402))
(define-constant err-not-reached (err u403))
(define-constant err-already-claimed (err u404))
(define-constant err-invalid-params (err u405))

(define-data-var next-milestone-id uint u1)

(define-map creator-milestones
  { creator: principal, milestone-id: uint }
  {
    milestone-type: uint,
    target-value: uint,
    current-value: uint,
    reward-amount: uint,
    is-reached: bool,
    is-claimed: bool,
    reach-block: uint
  }
)

(define-map supporter-participation
  { milestone-id: uint, supporter: principal }
  { contributed-at: uint, reward-claimed: bool }
)

(define-public (create-milestone (milestone-type uint) (target-value uint) (reward-amount uint))
  (let
    (
      (milestone-id (var-get next-milestone-id))
    )
    (asserts! (> target-value u0) err-invalid-params)
    (asserts! (> reward-amount u0) err-invalid-params)
    (asserts! (<= milestone-type u3) err-invalid-params)
    (map-set creator-milestones
      { creator: tx-sender, milestone-id: milestone-id }
      {
        milestone-type: milestone-type,
        target-value: target-value,
        current-value: u0,
        reward-amount: reward-amount,
        is-reached: false,
        is-claimed: false,
        reach-block: u0
      }
    )
    (var-set next-milestone-id (+ milestone-id u1))
    (ok milestone-id)
  )
)

(define-public (update-milestone-progress (creator principal) (milestone-id uint) (increment uint))
  (let
    (
      (milestone (unwrap! (map-get? creator-milestones { creator: creator, milestone-id: milestone-id }) err-milestone-not-found))
      (new-value (+ (get current-value milestone) increment))
    )
    (asserts! (not (get is-reached milestone)) err-already-claimed)
    (map-set creator-milestones
      { creator: creator, milestone-id: milestone-id }
      (merge milestone {
        current-value: new-value,
        is-reached: (>= new-value (get target-value milestone)),
        reach-block: (if (>= new-value (get target-value milestone)) stacks-block-height (get reach-block milestone))
      })
    )
    (ok new-value)
  )
)

(define-public (claim-milestone-reward (milestone-id uint))
  (let
    (
      (milestone (unwrap! (map-get? creator-milestones { creator: tx-sender, milestone-id: milestone-id }) err-milestone-not-found))
    )
    (asserts! (get is-reached milestone) err-not-reached)
    (asserts! (not (get is-claimed milestone)) err-already-claimed)
    (try! (as-contract (stx-transfer? (get reward-amount milestone) tx-sender tx-sender)))
    (map-set creator-milestones
      { creator: tx-sender, milestone-id: milestone-id }
      (merge milestone { is-claimed: true })
    )
    (ok (get reward-amount milestone))
  )
)

(define-read-only (get-milestone (creator principal) (milestone-id uint))
  (map-get? creator-milestones { creator: creator, milestone-id: milestone-id })
)

(define-read-only (get-milestone-progress (creator principal) (milestone-id uint))
  (match (map-get? creator-milestones { creator: creator, milestone-id: milestone-id })
    milestone (ok {
      current: (get current-value milestone),
      target: (get target-value milestone),
      percentage: (/ (* (get current-value milestone) u100) (get target-value milestone))
    })
    err-milestone-not-found
  )
)
