
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-percentage (err u103))
(define-constant err-insufficient-funds (err u104))
(define-constant err-already-exists (err u105))
(define-constant err-invalid-royalty-split (err u106))
(define-constant err-auction-not-found (err u107))
(define-constant err-auction-ended (err u108))
(define-constant err-bid-too-low (err u109))
(define-constant err-auction-active (err u110))

(define-data-var next-artwork-id uint u1)
(define-data-var platform-fee-percentage uint u250)

(define-map artworks
  { artwork-id: uint }
  {
    creator: principal,
    title: (string-ascii 100),
    price: uint,
    royalty-percentage: uint,
    total-sales: uint,
    is-active: bool
  }
)

(define-map artwork-royalty-recipients
  { artwork-id: uint, recipient: principal }
  { percentage: uint }
)

(define-map artwork-sales
  { artwork-id: uint, sale-id: uint }
  {
    buyer: principal,
    seller: principal,
    sale-price: uint,
    timestamp: uint
  }
)

(define-map user-balances
  { user: principal }
  { balance: uint }
)

(define-map next-sale-id
  { artwork-id: uint }
  { sale-id: uint }
)

(define-public (create-artwork (title (string-ascii 100)) (price uint) (royalty-percentage uint))
  (let
    (
      (artwork-id (var-get next-artwork-id))
    )
    (asserts! (and (> royalty-percentage u0) (<= royalty-percentage u5000)) err-invalid-percentage)
    (asserts! (> price u0) err-invalid-percentage)
    (map-set artworks
      { artwork-id: artwork-id }
      {
        creator: tx-sender,
        title: title,
        price: price,
        royalty-percentage: royalty-percentage,
        total-sales: u0,
        is-active: true
      }
    )
    (map-set artwork-royalty-recipients
      { artwork-id: artwork-id, recipient: tx-sender }
      { percentage: u10000 }
    )
    (map-set next-sale-id
      { artwork-id: artwork-id }
      { sale-id: u1 }
    )
    (var-set next-artwork-id (+ artwork-id u1))
    (ok artwork-id)
  )
)

(define-public (add-royalty-recipient (artwork-id uint) (recipient principal) (percentage uint))
  (let
    (
      (artwork (unwrap! (map-get? artworks { artwork-id: artwork-id }) err-not-found))
      (current-creator-split (unwrap! (map-get? artwork-royalty-recipients { artwork-id: artwork-id, recipient: (get creator artwork) }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get creator artwork)) err-unauthorized)
    (asserts! (and (> percentage u0) (<= percentage (get percentage current-creator-split))) err-invalid-percentage)
    (map-set artwork-royalty-recipients
      { artwork-id: artwork-id, recipient: (get creator artwork) }
      { percentage: (- (get percentage current-creator-split) percentage) }
    )
    (map-set artwork-royalty-recipients
      { artwork-id: artwork-id, recipient: recipient }
      { percentage: percentage }
    )
    (ok true)
  )
)

(define-public (purchase-artwork (artwork-id uint))
  (let
    (
      (artwork (unwrap! (map-get? artworks { artwork-id: artwork-id }) err-not-found))
      (sale-id-data (default-to { sale-id: u1 } (map-get? next-sale-id { artwork-id: artwork-id })))
      (current-sale-id (get sale-id sale-id-data))
      (artwork-price (get price artwork))
      (royalty-amount (/ (* artwork-price (get royalty-percentage artwork)) u10000))
      (platform-fee (/ (* artwork-price (var-get platform-fee-percentage)) u10000))
      (seller-amount (- (- artwork-price royalty-amount) platform-fee))
    )
    (asserts! (get is-active artwork) err-not-found)
    (asserts! (not (is-eq tx-sender (get creator artwork))) err-unauthorized)
    (try! (stx-transfer? artwork-price tx-sender (as-contract tx-sender)))
    (try! (distribute-royalties artwork-id royalty-amount))
    (try! (as-contract (stx-transfer? seller-amount tx-sender (get creator artwork))))
    (try! (as-contract (stx-transfer? platform-fee tx-sender contract-owner)))
    (map-set artwork-sales
      { artwork-id: artwork-id, sale-id: current-sale-id }
      {
        buyer: tx-sender,
        seller: (get creator artwork),
        sale-price: artwork-price,
        timestamp: stacks-block-height
      }
    )
    (map-set next-sale-id
      { artwork-id: artwork-id }
      { sale-id: (+ current-sale-id u1) }
    )
    (map-set artworks
      { artwork-id: artwork-id }
      (merge artwork { total-sales: (+ (get total-sales artwork) u1) })
    )
    (ok true)
  )
)

(define-public (resell-artwork (artwork-id uint) (new-price uint))
  (let
    (
      (artwork (unwrap! (map-get? artworks { artwork-id: artwork-id }) err-not-found))
      (sale-id-data (default-to { sale-id: u1 } (map-get? next-sale-id { artwork-id: artwork-id })))
      (current-sale-id (get sale-id sale-id-data))
      (last-sale (map-get? artwork-sales { artwork-id: artwork-id, sale-id: (- current-sale-id u1) }))
    )
    (asserts! (> new-price u0) err-invalid-percentage)
    (asserts! (get is-active artwork) err-not-found)
    (match last-sale
      sale-data (asserts! (is-eq tx-sender (get buyer sale-data)) err-unauthorized)
      (asserts! (is-eq tx-sender (get creator artwork)) err-unauthorized)
    )
    (map-set artworks
      { artwork-id: artwork-id }
      (merge artwork { price: new-price })
    )
    (ok true)
  )
)

(define-public (secondary-purchase (artwork-id uint))
  (let
    (
      (artwork (unwrap! (map-get? artworks { artwork-id: artwork-id }) err-not-found))
      (sale-id-data (default-to { sale-id: u1 } (map-get? next-sale-id { artwork-id: artwork-id })))
      (current-sale-id (get sale-id sale-id-data))
      (last-sale (map-get? artwork-sales { artwork-id: artwork-id, sale-id: (- current-sale-id u1) }))
      (artwork-price (get price artwork))
      (royalty-amount (/ (* artwork-price (get royalty-percentage artwork)) u10000))
      (platform-fee (/ (* artwork-price (var-get platform-fee-percentage)) u10000))
      (seller-amount (- (- artwork-price royalty-amount) platform-fee))
      (current-owner (match last-sale sale-data (get buyer sale-data) (get creator artwork)))
    )
    (asserts! (get is-active artwork) err-not-found)
    (asserts! (not (is-eq tx-sender current-owner)) err-unauthorized)
    (try! (stx-transfer? artwork-price tx-sender (as-contract tx-sender)))
    (try! (distribute-royalties artwork-id royalty-amount))
    (try! (as-contract (stx-transfer? seller-amount tx-sender current-owner)))
    (try! (as-contract (stx-transfer? platform-fee tx-sender contract-owner)))
    (map-set artwork-sales
      { artwork-id: artwork-id, sale-id: current-sale-id }
      {
        buyer: tx-sender,
        seller: current-owner,
        sale-price: artwork-price,
        timestamp: stacks-block-height
      }
    )
    (map-set next-sale-id
      { artwork-id: artwork-id }
      { sale-id: (+ current-sale-id u1) }
    )
    (map-set artworks
      { artwork-id: artwork-id }
      (merge artwork { total-sales: (+ (get total-sales artwork) u1) })
    )
    (ok true)
  )
)

(define-private (distribute-royalties (artwork-id uint) (total-royalty uint))
  (let
    (
      (artwork (unwrap! (map-get? artworks { artwork-id: artwork-id }) err-not-found))
      (creator (get creator artwork))
      (creator-royalty-data (unwrap! (map-get? artwork-royalty-recipients { artwork-id: artwork-id, recipient: creator }) err-not-found))
      (creator-amount (/ (* total-royalty (get percentage creator-royalty-data)) u10000))
    )
    (try! (as-contract (stx-transfer? creator-amount tx-sender creator)))
    (ok true)
  )
)

(define-public (withdraw-balance)
  (let
    (
      (user-balance-data (default-to { balance: u0 } (map-get? user-balances { user: tx-sender })))
      (balance (get balance user-balance-data))
    )
    (asserts! (> balance u0) err-insufficient-funds)
    (try! (as-contract (stx-transfer? balance tx-sender tx-sender)))
    (map-set user-balances
      { user: tx-sender }
      { balance: u0 }
    )
    (ok balance)
  )
)

(define-public (set-platform-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-fee u1000) err-invalid-percentage)
    (var-set platform-fee-percentage new-fee)
    (ok true)
  )
)

(define-public (deactivate-artwork (artwork-id uint))
  (let
    (
      (artwork (unwrap! (map-get? artworks { artwork-id: artwork-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get creator artwork)) err-unauthorized)
    (map-set artworks
      { artwork-id: artwork-id }
      (merge artwork { is-active: false })
    )
    (ok true)
  )
)

(define-read-only (get-artwork (artwork-id uint))
  (map-get? artworks { artwork-id: artwork-id })
)

(define-read-only (get-artwork-royalty-recipient (artwork-id uint) (recipient principal))
  (map-get? artwork-royalty-recipients { artwork-id: artwork-id, recipient: recipient })
)

(define-read-only (get-artwork-sale (artwork-id uint) (sale-id uint))
  (map-get? artwork-sales { artwork-id: artwork-id, sale-id: sale-id })
)

(define-read-only (get-user-balance (user principal))
  (default-to { balance: u0 } (map-get? user-balances { user: user }))
)

(define-read-only (get-platform-fee)
  (var-get platform-fee-percentage)
)

(define-read-only (get-next-artwork-id)
  (var-get next-artwork-id)
)

(define-read-only (get-current-owner (artwork-id uint))
  (let
    (
      (artwork (unwrap! (map-get? artworks { artwork-id: artwork-id }) (err "artwork not found")))
      (sale-id-data (default-to { sale-id: u1 } (map-get? next-sale-id { artwork-id: artwork-id })))
      (current-sale-id (get sale-id sale-id-data))
      (last-sale (map-get? artwork-sales { artwork-id: artwork-id, sale-id: (- current-sale-id u1) }))
    )
    (ok (match last-sale sale-data (get buyer sale-data) (get creator artwork)))
  )
)


(define-map artwork-auctions
  { artwork-id: uint }
  {
    seller: principal,
    min-bid: uint,
    current-bid: uint,
    current-bidder: (optional principal),
    end-block: uint,
    is-active: bool
  }
)

(define-public (start-auction (artwork-id uint) (min-bid uint) (duration uint))
  (let
    (
      (artwork (unwrap! (map-get? artworks { artwork-id: artwork-id }) err-not-found))
      (current-owner (unwrap! (get-current-owner artwork-id) err-not-found))
    )
    (asserts! (is-eq tx-sender current-owner) err-unauthorized)
    (asserts! (> min-bid u0) err-invalid-percentage)
    (asserts! (> duration u0) err-invalid-percentage)
    (asserts! (is-none (map-get? artwork-auctions { artwork-id: artwork-id })) err-already-exists)
    (map-set artwork-auctions
      { artwork-id: artwork-id }
      {
        seller: tx-sender,
        min-bid: min-bid,
        current-bid: u0,
        current-bidder: none,
        end-block: (+ stacks-block-height duration),
        is-active: true
      }
    )
    (ok true)
  )
)

(define-public (place-bid (artwork-id uint) (bid-amount uint))
  (let
    (
      (auction (unwrap! (map-get? artwork-auctions { artwork-id: artwork-id }) err-auction-not-found))
      (previous-bidder (get current-bidder auction))
      (previous-bid (get current-bid auction))
    )
    (asserts! (get is-active auction) err-auction-not-found)
    (asserts! (< stacks-block-height (get end-block auction)) err-auction-ended)
    (asserts! (>= bid-amount (get min-bid auction)) err-bid-too-low)
    (asserts! (> bid-amount previous-bid) err-bid-too-low)
    (try! (stx-transfer? bid-amount tx-sender (as-contract tx-sender)))
    (match previous-bidder
      bidder (try! (as-contract (stx-transfer? previous-bid tx-sender bidder)))
      true
    )
    (map-set artwork-auctions
      { artwork-id: artwork-id }
      (merge auction {
        current-bid: bid-amount,
        current-bidder: (some tx-sender)
      })
    )
    (ok true)
  )
)

(define-public (finalize-auction (artwork-id uint))
  (let
    (
      (auction (unwrap! (map-get? artwork-auctions { artwork-id: artwork-id }) err-auction-not-found))
      (artwork (unwrap! (map-get? artworks { artwork-id: artwork-id }) err-not-found))
      (final-price (get current-bid auction))
      (winner (unwrap! (get current-bidder auction) err-not-found))
    )
    (asserts! (get is-active auction) err-auction-not-found)
    (asserts! (>= stacks-block-height (get end-block auction)) err-auction-active)
    (asserts! (> final-price u0) err-insufficient-funds)
    (let
      (
        (royalty-amount (/ (* final-price (get royalty-percentage artwork)) u10000))
        (platform-fee (/ (* final-price (var-get platform-fee-percentage)) u10000))
        (seller-amount (- (- final-price royalty-amount) platform-fee))
      )
      (try! (distribute-royalties artwork-id royalty-amount))
      (try! (as-contract (stx-transfer? seller-amount tx-sender (get seller auction))))
      (try! (as-contract (stx-transfer? platform-fee tx-sender contract-owner)))
      (map-delete artwork-auctions { artwork-id: artwork-id })
      (ok winner)
    )
  )
)

(define-read-only (get-auction (artwork-id uint))
  (map-get? artwork-auctions { artwork-id: artwork-id })
)