(define-fungible-token festcoin)

(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-token-owner (err u101))
(define-constant err-insufficient-balance (err u102))
(define-constant err-festival-not-found (err u103))
(define-constant err-festival-ended (err u104))
(define-constant err-festival-not-ended (err u105))
(define-constant err-goal-not-reached (err u106))
(define-constant err-already-claimed (err u107))
(define-constant err-no-contribution (err u108))
(define-constant err-invalid-amount (err u109))

(define-data-var token-name (string-ascii 32) "Festcoin")
(define-data-var token-symbol (string-ascii 10) "FEST")
(define-data-var token-uri (optional (string-utf8 256)) none)
(define-data-var token-decimals uint u6)
(define-data-var next-festival-id uint u1)

(define-map festivals
  { festival-id: uint }
  {
    creator: principal,
    name: (string-utf8 100),
    description: (string-utf8 500),
    funding-goal: uint,
    current-funding: uint,
    end-block: uint,
    claimed: bool,
    active: bool
  }
)

(define-map contributions
  { festival-id: uint, contributor: principal }
  { amount: uint, refunded: bool }
)

(define-map user-balances
  { user: principal }
  { balance: uint }
)

(define-public (transfer (amount uint) (from principal) (to principal) (memo (optional (buff 34))))
  (begin
    (asserts! (or (is-eq from tx-sender) (is-eq from contract-caller)) err-not-token-owner)
    (ft-transfer? festcoin amount from to)
  )
)

(define-public (mint (amount uint) (recipient principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ft-mint? festcoin amount recipient)
  )
)

(define-public (create-festival (name (string-utf8 100)) (description (string-utf8 500)) (funding-goal uint) (duration-blocks uint))
  (let
    (
      (festival-id (var-get next-festival-id))
      (end-block (+ stacks-block-height duration-blocks))
    )
    (asserts! (> funding-goal u0) err-invalid-amount)
    (map-set festivals
      { festival-id: festival-id }
      {
        creator: tx-sender,
        name: name,
        description: description,
        funding-goal: funding-goal,
        current-funding: u0,
        end-block: end-block,
        claimed: false,
        active: true
      }
    )
    (var-set next-festival-id (+ festival-id u1))
    (ok festival-id)
  )
)

(define-public (contribute-to-festival (festival-id uint) (amount uint))
  (let
    (
      (festival (unwrap! (map-get? festivals { festival-id: festival-id }) err-festival-not-found))
      (existing-contribution (default-to { amount: u0, refunded: false } 
        (map-get? contributions { festival-id: festival-id, contributor: tx-sender })))
    )
    (asserts! (get active festival) err-festival-ended)
    (asserts! (< stacks-block-height (get end-block festival)) err-festival-ended)
    (asserts! (> amount u0) err-invalid-amount)
    
    (try! (ft-transfer? festcoin amount tx-sender (as-contract tx-sender)))
    
    (map-set festivals
      { festival-id: festival-id }
      (merge festival { current-funding: (+ (get current-funding festival) amount) })
    )
    
    (map-set contributions
      { festival-id: festival-id, contributor: tx-sender }
      { amount: (+ (get amount existing-contribution) amount), refunded: false }
    )
    
    (ok true)
  )
)

(define-public (claim-funding (festival-id uint))
  (let
    (
      (festival (unwrap! (map-get? festivals { festival-id: festival-id }) err-festival-not-found))
    )
    (asserts! (is-eq tx-sender (get creator festival)) err-not-token-owner)
    (asserts! (>= stacks-block-height (get end-block festival)) err-festival-not-ended)
    (asserts! (>= (get current-funding festival) (get funding-goal festival)) err-goal-not-reached)
    (asserts! (not (get claimed festival)) err-already-claimed)
    
    (try! (as-contract (ft-transfer? festcoin (get current-funding festival) tx-sender (get creator festival))))
    
    (map-set festivals
      { festival-id: festival-id }
      (merge festival { claimed: true, active: false })
    )
    
    (ok (get current-funding festival))
  )
)

(define-public (refund-contribution (festival-id uint))
  (let
    (
      (festival (unwrap! (map-get? festivals { festival-id: festival-id }) err-festival-not-found))
      (contribution (unwrap! (map-get? contributions { festival-id: festival-id, contributor: tx-sender }) err-no-contribution))
    )
    (asserts! (>= stacks-block-height (get end-block festival)) err-festival-not-ended)
    (asserts! (< (get current-funding festival) (get funding-goal festival)) err-goal-not-reached)
    (asserts! (not (get refunded contribution)) err-already-claimed)
    (asserts! (> (get amount contribution) u0) err-no-contribution)
    
    (try! (as-contract (ft-transfer? festcoin (get amount contribution) tx-sender tx-sender)))
    
    (map-set contributions
      { festival-id: festival-id, contributor: tx-sender }
      (merge contribution { refunded: true })
    )
    
    (ok (get amount contribution))
  )
)

(define-public (cancel-festival (festival-id uint))
  (let
    (
      (festival (unwrap! (map-get? festivals { festival-id: festival-id }) err-festival-not-found))
    )
    (asserts! (is-eq tx-sender (get creator festival)) err-not-token-owner)
    (asserts! (get active festival) err-festival-ended)
    
    (map-set festivals
      { festival-id: festival-id }
      (merge festival { active: false })
    )
    
    (ok true)
  )
)

(define-read-only (get-name)
  (ok (var-get token-name))
)

(define-read-only (get-symbol)
  (ok (var-get token-symbol))
)

(define-read-only (get-decimals)
  (ok (var-get token-decimals))
)

(define-read-only (get-balance (who principal))
  (ok (ft-get-balance festcoin who))
)

(define-read-only (get-total-supply)
  (ok (ft-get-supply festcoin))
)

(define-read-only (get-token-uri)
  (ok (var-get token-uri))
)

(define-read-only (get-festival (festival-id uint))
  (map-get? festivals { festival-id: festival-id })
)

(define-read-only (get-contribution (festival-id uint) (contributor principal))
  (map-get? contributions { festival-id: festival-id, contributor: contributor })
)

(define-read-only (get-festival-progress (festival-id uint))
  (match (map-get? festivals { festival-id: festival-id })
    festival (ok {
      current-funding: (get current-funding festival),
      funding-goal: (get funding-goal festival),
      progress-percentage: (/ (* (get current-funding festival) u100) (get funding-goal festival)),
      blocks-remaining: (if (> (get end-block festival) stacks-block-height)
                          (- (get end-block festival) stacks-block-height)
                          u0),
      is-funded: (>= (get current-funding festival) (get funding-goal festival)),
      is-active: (get active festival)
    })
    err-festival-not-found
  )
)

(define-read-only (is-festival-successful (festival-id uint))
  (match (map-get? festivals { festival-id: festival-id })
    festival (ok (and 
      (>= stacks-block-height (get end-block festival))
      (>= (get current-funding festival) (get funding-goal festival))
    ))
    err-festival-not-found
  )
)

(define-read-only (can-claim-refund (festival-id uint) (contributor principal))
  (match (map-get? festivals { festival-id: festival-id })
    festival (match (map-get? contributions { festival-id: festival-id, contributor: contributor })
      contribution (ok (and
        (>= stacks-block-height (get end-block festival))
        (< (get current-funding festival) (get funding-goal festival))
        (not (get refunded contribution))
        (> (get amount contribution) u0)
      ))
      (ok false)
    )
    err-festival-not-found
  )
)