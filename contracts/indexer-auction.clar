;; Indexer Auction Contract
;; Auction engine handling bids and settlements for indexer resources

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-auction-inactive (err u103))
(define-constant err-auction-ended (err u104))
(define-constant err-bid-too-low (err u105))
(define-constant err-unauthorized (err u106))
(define-constant err-already-settled (err u107))
(define-constant err-invalid-parameter (err u108))
(define-constant err-insufficient-balance (err u109))

;; Auction status constants
(define-constant STATUS-ACTIVE u1)
(define-constant STATUS-ENDED u2)
(define-constant STATUS-SETTLED u3)
(define-constant STATUS-CANCELLED u4)

;; Auction parameters
(define-data-var auction-count uint u0)
(define-data-var min-bid-increment uint u100000) ;; minimum bid increase in micro-STX
(define-data-var auction-extension uint u10) ;; blocks to extend if bid near end
(define-data-var extension-threshold uint u5) ;; blocks before end to trigger extension

;; Data structures
(define-map auctions
  uint
  {
    creator: principal,
    resource-id: (string-ascii 50),
    starting-price: uint,
    current-price: uint,
    start-block: uint,
    end-block: uint,
    highest-bidder: (optional principal),
    status: uint,
    settled: bool,
    bid-count: uint
  }
)

(define-map bids
  { auction-id: uint, bidder: principal }
  { amount: uint, timestamp: uint }
)

(define-map bidder-deposits
  { auction-id: uint, bidder: principal }
  uint
)

(define-map auction-resources
  (string-ascii 50)
  uint
)

;; Read-only functions
(define-read-only (get-auction (auction-id uint))
  (map-get? auctions auction-id)
)

(define-read-only (get-bid (auction-id uint) (bidder principal))
  (map-get? bids { auction-id: auction-id, bidder: bidder })
)

(define-read-only (get-bidder-deposit (auction-id uint) (bidder principal))
  (default-to u0 (map-get? bidder-deposits { auction-id: auction-id, bidder: bidder }))
)

(define-read-only (get-auction-count)
  (var-get auction-count)
)

(define-read-only (get-min-bid-increment)
  (var-get min-bid-increment)
)

(define-read-only (is-auction-active (auction-id uint))
  (match (get-auction auction-id)
    auction
      (and
        (is-eq (get status auction) STATUS-ACTIVE)
        (< stacks-block-height (get end-block auction))
      )
    false
  )
)

(define-read-only (get-minimum-next-bid (auction-id uint))
  (match (get-auction auction-id)
    auction
      (+ (get current-price auction) (var-get min-bid-increment))
    u0
  )
)

(define-read-only (get-auction-winner (auction-id uint))
  (match (get-auction auction-id)
    auction
      (get highest-bidder auction)
    none
  )
)

;; Public functions
(define-public (create-auction
  (resource-id (string-ascii 50))
  (starting-price uint)
  (duration uint)
)
  (let
    (
      (auction-id (+ (var-get auction-count) u1))
      (start-block stacks-block-height)
      (end-block (+ stacks-block-height duration))
    )
    (asserts! (> starting-price u0) err-invalid-parameter)
    (asserts! (> duration u0) err-invalid-parameter)
    (asserts! (is-none (map-get? auction-resources resource-id)) err-already-exists)
    
    (map-set auctions auction-id
      {
        creator: tx-sender,
        resource-id: resource-id,
        starting-price: starting-price,
        current-price: starting-price,
        start-block: start-block,
        end-block: end-block,
        highest-bidder: none,
        status: STATUS-ACTIVE,
        settled: false,
        bid-count: u0
      }
    )
    (map-set auction-resources resource-id auction-id)
    (var-set auction-count auction-id)
    (ok auction-id)
  )
)

(define-public (place-bid (auction-id uint) (bid-amount uint))
  (let
    (
      (auction (unwrap! (get-auction auction-id) err-not-found))
      (min-bid (get-minimum-next-bid auction-id))
      (bidder tx-sender)
    )
    (asserts! (is-auction-active auction-id) err-auction-inactive)
    (asserts! (>= bid-amount min-bid) err-bid-too-low)
    (asserts! (not (is-eq (some bidder) (get highest-bidder auction))) err-invalid-parameter)
    
    ;; Record the bid
    (map-set bids
      { auction-id: auction-id, bidder: bidder }
      { amount: bid-amount, timestamp: stacks-block-height }
    )
    
    ;; Update deposit tracking
    (map-set bidder-deposits
      { auction-id: auction-id, bidder: bidder }
      bid-amount
    )
    
    ;; Update auction with new highest bid
    (map-set auctions auction-id
      (merge auction
        {
          current-price: bid-amount,
          highest-bidder: (some bidder),
          bid-count: (+ (get bid-count auction) u1),
          end-block: (if (< (- (get end-block auction) stacks-block-height) (var-get extension-threshold))
            (+ (get end-block auction) (var-get auction-extension))
            (get end-block auction)
          )
        }
      )
    )
    (ok true)
  )
)

(define-public (finalize-auction (auction-id uint))
  (let
    (
      (auction (unwrap! (get-auction auction-id) err-not-found))
    )
    (asserts! (>= stacks-block-height (get end-block auction)) err-auction-inactive)
    (asserts! (is-eq (get status auction) STATUS-ACTIVE) err-auction-inactive)
    
    (map-set auctions auction-id
      (merge auction
        { status: STATUS-ENDED }
      )
    )
    (ok true)
  )
)

(define-public (settle-auction (auction-id uint))
  (let
    (
      (auction (unwrap! (get-auction auction-id) err-not-found))
    )
    (asserts! (is-eq (get status auction) STATUS-ENDED) err-auction-inactive)
    (asserts! (not (get settled auction)) err-already-settled)
    
    (map-set auctions auction-id
      (merge auction
        {
          status: STATUS-SETTLED,
          settled: true
        }
      )
    )
    (ok (get highest-bidder auction))
  )
)

(define-public (cancel-auction (auction-id uint))
  (let
    (
      (auction (unwrap! (get-auction auction-id) err-not-found))
    )
    (asserts! (is-eq tx-sender (get creator auction)) err-unauthorized)
    (asserts! (is-eq (get status auction) STATUS-ACTIVE) err-auction-inactive)
    (asserts! (is-eq (get bid-count auction) u0) err-invalid-parameter)
    
    (map-set auctions auction-id
      (merge auction
        { status: STATUS-CANCELLED }
      )
    )
    (ok true)
  )
)

(define-public (withdraw-losing-bid (auction-id uint))
  (let
    (
      (auction (unwrap! (get-auction auction-id) err-not-found))
      (bidder tx-sender)
      (deposit (get-bidder-deposit auction-id bidder))
    )
    (asserts! (>= (get status auction) STATUS-ENDED) err-auction-inactive)
    (asserts! (not (is-eq (some bidder) (get highest-bidder auction))) err-unauthorized)
    (asserts! (> deposit u0) err-insufficient-balance)
    
    (map-delete bidder-deposits { auction-id: auction-id, bidder: bidder })
    (ok deposit)
  )
)

(define-public (update-min-bid-increment (new-increment uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> new-increment u0) err-invalid-parameter)
    (var-set min-bid-increment new-increment)
    (ok true)
  )
)

(define-public (update-auction-extension (new-extension uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> new-extension u0) err-invalid-parameter)
    (var-set auction-extension new-extension)
    (ok true)
  )
)

(define-public (update-extension-threshold (new-threshold uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> new-threshold u0) err-invalid-parameter)
    (var-set extension-threshold new-threshold)
    (ok true)
  )
)

;; title: indexer-auction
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

