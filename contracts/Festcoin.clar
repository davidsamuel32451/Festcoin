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
(define-constant err-voting-ended (err u110))
(define-constant err-voting-not-ended (err u111))
(define-constant err-already-voted (err u112))
(define-constant err-proposal-not-found (err u113))
(define-constant err-insufficient-tokens (err u114))
(define-constant err-proposal-not-approved (err u115))
(define-constant err-voting-in-progress (err u116))
(define-constant err-ticket-not-found (err u117))
(define-constant err-ticket-sold-out (err u118))
(define-constant err-invalid-ticket-tier (err u119))
(define-constant err-ticket-sales-not-active (err u120))
(define-constant err-ticket-already-used (err u121))
(define-constant err-not-ticket-owner (err u122))
(define-constant err-invalid-ticket-price (err u123))

(define-data-var token-name (string-ascii 32) "Festcoin")
(define-data-var token-symbol (string-ascii 10) "FEST")
(define-data-var token-uri (optional (string-utf8 256)) none)
(define-data-var token-decimals uint u6)
(define-data-var next-festival-id uint u1)
(define-data-var next-proposal-id uint u1)
(define-data-var minimum-vote-tokens uint u100)
(define-data-var next-ticket-id uint u1)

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

(define-map festival-proposals
  { proposal-id: uint }
  {
    proposer: principal,
    name: (string-utf8 100),
    description: (string-utf8 500),
    funding-goal: uint,
    duration-blocks: uint,
    voting-end-block: uint,
    yes-votes: uint,
    no-votes: uint,
    total-voting-power: uint,
    approved: bool,
    voting-active: bool,
    festival-created: bool
  }
)

(define-map proposal-votes
  { proposal-id: uint, voter: principal }
  {
    vote-choice: bool,
    voting-power: uint,
    voted: bool
  }
)

(define-map voter-snapshots
  { proposal-id: uint, voter: principal }
  { token-balance: uint }
)

(define-map ticket-tiers
  { festival-id: uint, tier-id: uint }
  {
    tier-name: (string-utf8 50),
    price: uint,
    max-supply: uint,
    current-supply: uint,
    benefits: (string-utf8 200),
    active: bool
  }
)

(define-map festival-tickets
  { ticket-id: uint }
  {
    festival-id: uint,
    tier-id: uint,
    owner: principal,
    purchase-price: uint,
    purchased-at-block: uint,
    used: bool,
    transferable: bool
  }
)

(define-map festival-ticket-sales
  { festival-id: uint }
  {
    total-revenue: uint,
    tickets-sold: uint,
    sales-active: bool,
    revenue-claimed: bool
  }
)

(define-map ticket-ownership
  { owner: principal, ticket-id: uint }
  { owned: bool }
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

(define-public (propose-festival (name (string-utf8 100)) (description (string-utf8 500)) (funding-goal uint) (duration-blocks uint) (voting-duration-blocks uint))
  (let
    (
      (proposal-id (var-get next-proposal-id))
      (voting-end-block (+ stacks-block-height voting-duration-blocks))
    )
    (asserts! (> funding-goal u0) err-invalid-amount)
    (asserts! (> voting-duration-blocks u0) err-invalid-amount)
    (asserts! (> duration-blocks u0) err-invalid-amount)
    
    (map-set festival-proposals
      { proposal-id: proposal-id }
      {
        proposer: tx-sender,
        name: name,
        description: description,
        funding-goal: funding-goal,
        duration-blocks: duration-blocks,
        voting-end-block: voting-end-block,
        yes-votes: u0,
        no-votes: u0,
        total-voting-power: u0,
        approved: false,
        voting-active: true,
        festival-created: false
      }
    )
    (var-set next-proposal-id (+ proposal-id u1))
    (ok proposal-id)
  )
)

(define-public (vote-on-proposal (proposal-id uint) (vote-choice bool))
  (let
    (
      (proposal (unwrap! (map-get? festival-proposals { proposal-id: proposal-id }) err-proposal-not-found))
      (voter-balance (ft-get-balance festcoin tx-sender))
      (existing-vote (default-to { vote-choice: false, voting-power: u0, voted: false }
        (map-get? proposal-votes { proposal-id: proposal-id, voter: tx-sender })))
    )
    (asserts! (get voting-active proposal) err-voting-ended)
    (asserts! (< stacks-block-height (get voting-end-block proposal)) err-voting-ended)
    (asserts! (not (get voted existing-vote)) err-already-voted)
    (asserts! (>= voter-balance (var-get minimum-vote-tokens)) err-insufficient-tokens)
    
    (map-set voter-snapshots
      { proposal-id: proposal-id, voter: tx-sender }
      { token-balance: voter-balance }
    )
    
    (map-set proposal-votes
      { proposal-id: proposal-id, voter: tx-sender }
      {
        vote-choice: vote-choice,
        voting-power: voter-balance,
        voted: true
      }
    )
    
    (map-set festival-proposals
      { proposal-id: proposal-id }
      (merge proposal {
        yes-votes: (if vote-choice (+ (get yes-votes proposal) voter-balance) (get yes-votes proposal)),
        no-votes: (if vote-choice (get no-votes proposal) (+ (get no-votes proposal) voter-balance)),
        total-voting-power: (+ (get total-voting-power proposal) voter-balance)
      })
    )
    
    (ok true)
  )
)

(define-public (finalize-proposal-voting (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? festival-proposals { proposal-id: proposal-id }) err-proposal-not-found))
    )
    (asserts! (get voting-active proposal) err-voting-ended)
    (asserts! (>= stacks-block-height (get voting-end-block proposal)) err-voting-not-ended)
    
    (let
      (
        (approval-threshold (/ (get total-voting-power proposal) u2))
        (is-approved (> (get yes-votes proposal) approval-threshold))
      )
      (map-set festival-proposals
        { proposal-id: proposal-id }
        (merge proposal {
          approved: is-approved,
          voting-active: false
        })
      )
      (ok is-approved)
    )
  )
)

(define-public (create-festival-from-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? festival-proposals { proposal-id: proposal-id }) err-proposal-not-found))
      (festival-id (var-get next-festival-id))
      (end-block (+ stacks-block-height (get duration-blocks proposal)))
    )
    (asserts! (is-eq tx-sender (get proposer proposal)) err-not-token-owner)
    (asserts! (get approved proposal) err-proposal-not-approved)
    (asserts! (not (get voting-active proposal)) err-voting-in-progress)
    (asserts! (not (get festival-created proposal)) err-already-claimed)
    
    (map-set festivals
      { festival-id: festival-id }
      {
        creator: tx-sender,
        name: (get name proposal),
        description: (get description proposal),
        funding-goal: (get funding-goal proposal),
        current-funding: u0,
        end-block: end-block,
        claimed: false,
        active: true
      }
    )
    
    (map-set festival-proposals
      { proposal-id: proposal-id }
      (merge proposal { festival-created: true })
    )
    
    (var-set next-festival-id (+ festival-id u1))
    (ok festival-id)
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

(define-public (create-ticket-tier (festival-id uint) (tier-id uint) (tier-name (string-utf8 50)) (price uint) (max-supply uint) (benefits (string-utf8 200)))
  (let
    (
      (festival (unwrap! (map-get? festivals { festival-id: festival-id }) err-festival-not-found))
    )
    (asserts! (is-eq tx-sender (get creator festival)) err-not-token-owner)
    (asserts! (get active festival) err-festival-ended)
    (asserts! (> price u0) err-invalid-ticket-price)
    (asserts! (> max-supply u0) err-invalid-amount)
    
    (map-set ticket-tiers
      { festival-id: festival-id, tier-id: tier-id }
      {
        tier-name: tier-name,
        price: price,
        max-supply: max-supply,
        current-supply: u0,
        benefits: benefits,
        active: true
      }
    )
    
    (if (is-none (map-get? festival-ticket-sales { festival-id: festival-id }))
      (map-set festival-ticket-sales
        { festival-id: festival-id }
        {
          total-revenue: u0,
          tickets-sold: u0,
          sales-active: true,
          revenue-claimed: false
        }
      )
      true
    )
    
    (ok true)
  )
)

(define-public (activate-ticket-sales (festival-id uint))
  (let
    (
      (festival (unwrap! (map-get? festivals { festival-id: festival-id }) err-festival-not-found))
    )
    (asserts! (is-eq tx-sender (get creator festival)) err-not-token-owner)
    (asserts! (get active festival) err-festival-ended)
    
    (map-set festival-ticket-sales
      { festival-id: festival-id }
      (merge 
        (default-to { total-revenue: u0, tickets-sold: u0, sales-active: false, revenue-claimed: false }
          (map-get? festival-ticket-sales { festival-id: festival-id }))
        { sales-active: true }
      )
    )
    
    (ok true)
  )
)

(define-public (purchase-ticket (festival-id uint) (tier-id uint))
  (let
    (
      (festival (unwrap! (map-get? festivals { festival-id: festival-id }) err-festival-not-found))
      (tier (unwrap! (map-get? ticket-tiers { festival-id: festival-id, tier-id: tier-id }) err-invalid-ticket-tier))
      (sales-info (unwrap! (map-get? festival-ticket-sales { festival-id: festival-id }) err-ticket-sales-not-active))
      (ticket-id (var-get next-ticket-id))
    )
    (asserts! (get active festival) err-festival-ended)
    (asserts! (get active tier) err-invalid-ticket-tier)
    (asserts! (get sales-active sales-info) err-ticket-sales-not-active)
    (asserts! (< (get current-supply tier) (get max-supply tier)) err-ticket-sold-out)
    
    (try! (ft-transfer? festcoin (get price tier) tx-sender (as-contract tx-sender)))
    
    (map-set festival-tickets
      { ticket-id: ticket-id }
      {
        festival-id: festival-id,
        tier-id: tier-id,
        owner: tx-sender,
        purchase-price: (get price tier),
        purchased-at-block: stacks-block-height,
        used: false,
        transferable: true
      }
    )
    
    (map-set ticket-ownership
      { owner: tx-sender, ticket-id: ticket-id }
      { owned: true }
    )
    
    (map-set ticket-tiers
      { festival-id: festival-id, tier-id: tier-id }
      (merge tier { current-supply: (+ (get current-supply tier) u1) })
    )
    
    (map-set festival-ticket-sales
      { festival-id: festival-id }
      (merge sales-info {
        total-revenue: (+ (get total-revenue sales-info) (get price tier)),
        tickets-sold: (+ (get tickets-sold sales-info) u1)
      })
    )
    
    (var-set next-ticket-id (+ ticket-id u1))
    (ok ticket-id)
  )
)

(define-public (transfer-ticket (ticket-id uint) (new-owner principal))
  (let
    (
      (ticket (unwrap! (map-get? festival-tickets { ticket-id: ticket-id }) err-ticket-not-found))
    )
    (asserts! (is-eq tx-sender (get owner ticket)) err-not-ticket-owner)
    (asserts! (get transferable ticket) err-not-token-owner)
    (asserts! (not (get used ticket)) err-ticket-already-used)
    
    (map-set festival-tickets
      { ticket-id: ticket-id }
      (merge ticket { owner: new-owner })
    )
    
    (map-set ticket-ownership
      { owner: tx-sender, ticket-id: ticket-id }
      { owned: false }
    )
    
    (map-set ticket-ownership
      { owner: new-owner, ticket-id: ticket-id }
      { owned: true }
    )
    
    (ok true)
  )
)

(define-public (use-ticket (ticket-id uint))
  (let
    (
      (ticket (unwrap! (map-get? festival-tickets { ticket-id: ticket-id }) err-ticket-not-found))
      (festival (unwrap! (map-get? festivals { festival-id: (get festival-id ticket) }) err-festival-not-found))
    )
    (asserts! (is-eq tx-sender (get creator festival)) err-not-token-owner)
    (asserts! (not (get used ticket)) err-ticket-already-used)
    
    (map-set festival-tickets
      { ticket-id: ticket-id }
      (merge ticket { used: true })
    )
    
    (ok true)
  )
)

(define-public (claim-ticket-revenue (festival-id uint))
  (let
    (
      (festival (unwrap! (map-get? festivals { festival-id: festival-id }) err-festival-not-found))
      (sales-info (unwrap! (map-get? festival-ticket-sales { festival-id: festival-id }) err-ticket-sales-not-active))
    )
    (asserts! (is-eq tx-sender (get creator festival)) err-not-token-owner)
    (asserts! (not (get revenue-claimed sales-info)) err-already-claimed)
    (asserts! (> (get total-revenue sales-info) u0) err-no-contribution)
    
    (try! (as-contract (ft-transfer? festcoin (get total-revenue sales-info) tx-sender (get creator festival))))
    
    (map-set festival-ticket-sales
      { festival-id: festival-id }
      (merge sales-info { revenue-claimed: true })
    )
    
    (ok (get total-revenue sales-info))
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

(define-read-only (get-proposal (proposal-id uint))
  (map-get? festival-proposals { proposal-id: proposal-id })
)

(define-read-only (get-proposal-vote (proposal-id uint) (voter principal))
  (map-get? proposal-votes { proposal-id: proposal-id, voter: voter })
)

(define-read-only (get-voter-snapshot (proposal-id uint) (voter principal))
  (map-get? voter-snapshots { proposal-id: proposal-id, voter: voter })
)

(define-read-only (get-proposal-results (proposal-id uint))
  (match (map-get? festival-proposals { proposal-id: proposal-id })
    proposal (ok {
      yes-votes: (get yes-votes proposal),
      no-votes: (get no-votes proposal),
      total-voting-power: (get total-voting-power proposal),
      approval-threshold: (/ (get total-voting-power proposal) u2),
      is-approved: (get approved proposal),
      voting-active: (get voting-active proposal),
      blocks-remaining: (if (> (get voting-end-block proposal) stacks-block-height)
                          (- (get voting-end-block proposal) stacks-block-height)
                          u0)
    })
    err-proposal-not-found
  )
)

(define-read-only (can-vote-on-proposal (proposal-id uint) (voter principal))
  (match (map-get? festival-proposals { proposal-id: proposal-id })
    proposal (match (map-get? proposal-votes { proposal-id: proposal-id, voter: voter })
      existing-vote (ok (and
        (get voting-active proposal)
        (< stacks-block-height (get voting-end-block proposal))
        (not (get voted existing-vote))
        (>= (ft-get-balance festcoin voter) (var-get minimum-vote-tokens))
      ))
      (ok (and
        (get voting-active proposal)
        (< stacks-block-height (get voting-end-block proposal))
        (>= (ft-get-balance festcoin voter) (var-get minimum-vote-tokens))
      ))
    )
    err-proposal-not-found
  )
)

(define-read-only (get-voting-power (voter principal))
  (ok (ft-get-balance festcoin voter))
)

(define-read-only (get-minimum-vote-tokens)
  (ok (var-get minimum-vote-tokens))
)

(define-public (set-minimum-vote-tokens (new-minimum uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set minimum-vote-tokens new-minimum)
    (ok true)
  )
)

(define-read-only (get-ticket-tier (festival-id uint) (tier-id uint))
  (map-get? ticket-tiers { festival-id: festival-id, tier-id: tier-id })
)

(define-read-only (get-festival-ticket (ticket-id uint))
  (map-get? festival-tickets { ticket-id: ticket-id })
)

(define-read-only (get-ticket-sales-info (festival-id uint))
  (map-get? festival-ticket-sales { festival-id: festival-id })
)

(define-read-only (get-ticket-availability (festival-id uint) (tier-id uint))
  (match (map-get? ticket-tiers { festival-id: festival-id, tier-id: tier-id })
    tier (ok {
      available: (- (get max-supply tier) (get current-supply tier)),
      max-supply: (get max-supply tier),
      current-supply: (get current-supply tier),
      price: (get price tier),
      active: (get active tier)
    })
    err-invalid-ticket-tier
  )
)

(define-read-only (owns-ticket (owner principal) (ticket-id uint))
  (default-to false (get owned (map-get? ticket-ownership { owner: owner, ticket-id: ticket-id })))
)

(define-read-only (is-ticket-valid (ticket-id uint))
  (match (map-get? festival-tickets { ticket-id: ticket-id })
    ticket (ok (and
      (not (get used ticket))
      (get transferable ticket)
    ))
    err-ticket-not-found
  )
)

(define-read-only (get-festival-revenue-summary (festival-id uint))
  (match (map-get? festival-ticket-sales { festival-id: festival-id })
    sales-info (ok {
      ticket-revenue: (get total-revenue sales-info),
      tickets-sold: (get tickets-sold sales-info),
      revenue-claimed: (get revenue-claimed sales-info),
      sales-active: (get sales-active sales-info)
    })
    (ok {
      ticket-revenue: u0,
      tickets-sold: u0,
      revenue-claimed: false,
      sales-active: false
    })
  )
)



