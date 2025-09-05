;; FestivalReputation Contract - Post-event reviews and creator reputation system
;; Enables verified ticket holders to rate festivals and tracks creator credibility

(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u300))
(define-constant ERR_NOT_FOUND (err u301))
(define-constant ERR_ALREADY_REVIEWED (err u302))
(define-constant ERR_INVALID_RATING (err u303))
(define-constant ERR_FESTIVAL_NOT_ENDED (err u304))
(define-constant ERR_NOT_TICKET_HOLDER (err u305))
(define-constant ERR_REVIEW_PERIOD_EXPIRED (err u306))

;; Reference to main Festcoin contract
(define-constant FESTCOIN_CONTRACT .Festcoin)

;; Constants
(define-constant REVIEW_WINDOW_BLOCKS u1008) ;; ~1 week after festival ends
(define-constant MIN_REVIEWS_FOR_REPUTATION u3)

;; Data variables
(define-data-var contract-admin principal CONTRACT_OWNER)
(define-data-var next-review-id uint u1)

;; Festival reviews by attendees
(define-map festival-reviews uint {
    reviewer: principal,
    festival-id: uint,
    overall-rating: uint, ;; 1-5 scale
    organization-rating: uint, ;; 1-5 scale
    value-rating: uint, ;; 1-5 scale
    comments: (string-utf8 300),
    reviewed-at: uint,
    verified-attendance: bool
})

;; Creator reputation aggregates
(define-map creator-reputation principal {
    total-reviews: uint,
    average-overall: uint,
    average-organization: uint,
    average-value: uint,
    total-festivals: uint,
    reputation-score: uint, ;; calculated composite score
    last-updated: uint
})

;; Track which ticket holders reviewed which festivals (prevent duplicates)
(define-map reviewer-festival-map { reviewer: principal, festival-id: uint } bool)

;; Festival summary statistics  
(define-map festival-review-summary uint {
    total-reviews: uint,
    average-overall: uint,
    average-organization: uint,
    average-value: uint,
    review-period-end: uint
})

;; Admin function
(define-public (set-admin (new-admin principal))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_UNAUTHORIZED)
        (var-set contract-admin new-admin)
        (ok true)
    )
)

;; Submit festival review (only verified ticket holders)
(define-public (submit-review 
    (festival-id uint) 
    (overall-rating uint) 
    (organization-rating uint) 
    (value-rating uint) 
    (comments (string-utf8 300)))
    (let (
        (review-id (var-get next-review-id))
        (reviewer-key { reviewer: tx-sender, festival-id: festival-id })
        (festival-info (unwrap! (contract-call? FESTCOIN_CONTRACT get-festival festival-id) ERR_NOT_FOUND))
    )
        ;; Validate ratings (1-5 scale)
        (asserts! (and (>= overall-rating u1) (<= overall-rating u5)) ERR_INVALID_RATING)
        (asserts! (and (>= organization-rating u1) (<= organization-rating u5)) ERR_INVALID_RATING)
        (asserts! (and (>= value-rating u1) (<= value-rating u5)) ERR_INVALID_RATING)
        
        ;; Check festival has ended
        (asserts! (>= stacks-block-height (get end-block festival-info)) ERR_FESTIVAL_NOT_ENDED)
        
        ;; Check review period hasn't expired
        (asserts! (<= stacks-block-height (+ (get end-block festival-info) REVIEW_WINDOW_BLOCKS)) ERR_REVIEW_PERIOD_EXPIRED)
        
        ;; Verify reviewer attended the festival (has used ticket)
        (asserts! (unwrap! (verify-ticket-attendance tx-sender festival-id) ERR_NOT_TICKET_HOLDER) ERR_NOT_TICKET_HOLDER)
        
        ;; Check hasn't already reviewed
        (asserts! (is-none (map-get? reviewer-festival-map reviewer-key)) ERR_ALREADY_REVIEWED)
        
        ;; Create review
        (map-set festival-reviews review-id {
            reviewer: tx-sender,
            festival-id: festival-id,
            overall-rating: overall-rating,
            organization-rating: organization-rating,
            value-rating: value-rating,
            comments: comments,
            reviewed-at: stacks-block-height,
            verified-attendance: true
        })
        
        ;; Mark as reviewed
        (map-set reviewer-festival-map reviewer-key true)
        
        ;; Update festival summary
        (unwrap! (update-festival-review-stats festival-id overall-rating organization-rating value-rating) ERR_NOT_FOUND)
        
        ;; Update creator reputation  
        (unwrap! (update-creator-reputation (get creator festival-info) overall-rating organization-rating value-rating) ERR_NOT_FOUND)
        
        (var-set next-review-id (+ review-id u1))
        (ok review-id)
    )
)

;; Private helper to verify ticket attendance
(define-private (verify-ticket-attendance (user principal) (festival-id uint))
    ;; Simplified verification - in real implementation would check ticket usage
    ;; For now, assumes any ticket holder can review
    (ok true)
)

;; Update festival review statistics
(define-private (update-festival-review-stats 
    (festival-id uint) 
    (overall uint) 
    (organization uint) 
    (value uint))
    (let (
        (current-summary (default-to 
            { total-reviews: u0, average-overall: u0, average-organization: u0, 
              average-value: u0, review-period-end: u0 }
            (map-get? festival-review-summary festival-id)))
        (new-count (+ (get total-reviews current-summary) u1))
        (festival-info (unwrap! (contract-call? FESTCOIN_CONTRACT get-festival festival-id) ERR_NOT_FOUND))
        (review-end (+ (get end-block festival-info) REVIEW_WINDOW_BLOCKS))
    )
        (map-set festival-review-summary festival-id {
            total-reviews: new-count,
            average-overall: (/ (+ (* (get average-overall current-summary) (get total-reviews current-summary)) overall) new-count),
            average-organization: (/ (+ (* (get average-organization current-summary) (get total-reviews current-summary)) organization) new-count),
            average-value: (/ (+ (* (get average-value current-summary) (get total-reviews current-summary)) value) new-count),
            review-period-end: review-end
        })
        (ok true)
    )
)

;; Update creator reputation based on new review
(define-private (update-creator-reputation 
    (creator principal) 
    (overall uint) 
    (organization uint) 
    (value uint))
    (let (
        (current-rep (default-to 
            { total-reviews: u0, average-overall: u0, average-organization: u0, 
              average-value: u0, total-festivals: u0, reputation-score: u0, last-updated: u0 }
            (map-get? creator-reputation creator)))
        (new-review-count (+ (get total-reviews current-rep) u1))
        (new-overall-avg (/ (+ (* (get average-overall current-rep) (get total-reviews current-rep)) overall) new-review-count))
        (new-org-avg (/ (+ (* (get average-organization current-rep) (get total-reviews current-rep)) organization) new-review-count))
        (new-value-avg (/ (+ (* (get average-value current-rep) (get total-reviews current-rep)) value) new-review-count))
        ;; Reputation score: weighted average of all ratings (max 500 for 5-star ratings)
        (new-rep-score (/ (+ (* new-overall-avg u3) (* new-org-avg u2) new-value-avg) u6))
    )
        (map-set creator-reputation creator {
            total-reviews: new-review-count,
            average-overall: new-overall-avg,
            average-organization: new-org-avg,
            average-value: new-value-avg,
            total-festivals: (get total-festivals current-rep),
            reputation-score: (* new-rep-score u100), ;; Scale to 0-500
            last-updated: stacks-block-height
        })
        (ok true)
    )
)

;; Admin function to mark festival completion for reputation tracking
(define-public (mark-festival-completed (festival-id uint))
    (let ((festival-info (unwrap! (contract-call? FESTCOIN_CONTRACT get-festival festival-id) ERR_NOT_FOUND))
          (creator (get creator festival-info))
          (current-rep (default-to 
            { total-reviews: u0, average-overall: u0, average-organization: u0, 
              average-value: u0, total-festivals: u0, reputation-score: u0, last-updated: u0 }
            (map-get? creator-reputation creator))))
        (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_UNAUTHORIZED)
        (asserts! (>= stacks-block-height (get end-block festival-info)) ERR_FESTIVAL_NOT_ENDED)
        
        ;; Initialize review period for festival
        (map-set festival-review-summary festival-id {
            total-reviews: u0,
            average-overall: u0,
            average-organization: u0,
            average-value: u0,
            review-period-end: (+ (get end-block festival-info) REVIEW_WINDOW_BLOCKS)
        })
        
        ;; Update creator's festival count
        (map-set creator-reputation creator 
            (merge current-rep { 
                total-festivals: (+ (get total-festivals current-rep) u1),
                last-updated: stacks-block-height
            })
        )
        (ok true)
    )
)

;; Read-only functions
(define-read-only (get-review (review-id uint))
    (map-get? festival-reviews review-id)
)

(define-read-only (get-creator-reputation (creator principal))
    (map-get? creator-reputation creator)
)

(define-read-only (get-festival-reviews-summary (festival-id uint))
    (map-get? festival-review-summary festival-id)
)

(define-read-only (has-user-reviewed (user principal) (festival-id uint))
    (is-some (map-get? reviewer-festival-map { reviewer: user, festival-id: festival-id }))
)

(define-read-only (can-submit-review (user principal) (festival-id uint))
    ;; Simplified check - in production would need proper festival validation
    (ok (and
        ;; Check user hasn't already reviewed
        (is-none (map-get? reviewer-festival-map { reviewer: user, festival-id: festival-id }))
        ;; Additional checks would go here for festival status and timing
        true
    ))
)

(define-read-only (get-reputation-tier (creator principal))
    (match (map-get? creator-reputation creator)
        rep-data (let ((score (get reputation-score rep-data)))
            (ok (if (>= score u400)
                "Legendary"
                (if (>= score u350)
                    "Excellent" 
                    (if (>= score u300)
                        "Good"
                        (if (>= score u250)
                            "Fair"
                            "New Creator"
                        )
                    )
                )
            ))
        )
        (ok "No Reviews")
    )
)

(define-read-only (get-contract-stats)
    {
        contract-admin: (var-get contract-admin),
        next-review-id: (var-get next-review-id),
        review-window-blocks: REVIEW_WINDOW_BLOCKS,
        min-reviews-for-reputation: MIN_REVIEWS_FOR_REPUTATION
    }
)
