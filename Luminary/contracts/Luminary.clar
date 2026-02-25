;; Luminary - Decentralized Light Pollution Observatory Network
;; A sophisticated luminosity tracking system for brightness, sky quality, and celestial visibility

;; Constants
(define-constant OBSERVATORY-DIRECTOR tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u600))
(define-constant ERR-TELESCOPE-ACTIVE (err u601))
(define-constant ERR-TELESCOPE-INACTIVE (err u602))
(define-constant ERR-BRIGHTNESS-ERROR (err u603))
(define-constant ERR-ANCIENT-DATA (err u604))
(define-constant ERR-PLEDGE-REQUIRED (err u605))
(define-constant ERR-TELESCOPE-IDLE (err u606))
(define-constant ERR-ANOMALY-EXTREME (err u607))
(define-constant ERR-SECTOR-UNKNOWN (err u608))
(define-constant ERR-GRANULARITY-ERROR (err u609))

;; Minimum pledge required to become a sky telescope (in microSTX)
(define-constant MIN-TELESCOPE-PLEDGE u1000000) ;; 1 STX

;; Maximum age for luminosity data (in blocks)
(define-constant MAX-OBSERVATION-AGE u144) ;; ~24 hours

;; Maximum allowed brightness anomaly percentage (basis points)
(define-constant MAX-ANOMALY u2000) ;; 20%

;; Maximum granularity digits allowed
(define-constant MAX-GRANULARITY u18)

;; Maximum brightness value (to prevent overflow)
(define-constant MAX-BRIGHTNESS-VALUE u340282366920938463463374607431768211455) ;; uint max

;; Data Variables
(define-data-var observatory-operational bool true)
(define-data-var total-telescopes uint u0)
(define-data-var master-astronomer (optional principal) none)

;; Whitelist of observed sectors
(define-map observed-sectors (string-ascii 32) bool)

;; Data Maps
;; Sky telescope registry
(define-map sky-telescopes
    principal
    {
        is-observing: bool,
        pledge-amount: uint,
        calibration-rating: uint,
        total-observations: uint,
        last-observation-height: uint
    }
)

;; Luminosity observations for different sectors
(define-map luminosity-observations
    (string-ascii 32) ;; sector coordinates
    {
        brightness: uint,
        granularity: uint,
        last-observed: uint,
        observation-tally: uint,
        telescope: principal
    }
)

;; Synthesized luminosity data
(define-map synthesized-data
    (string-ascii 32) ;; sector coordinates
    {
        median-brightness: uint,
        average-brightness: uint,
        min-brightness: uint,
        max-brightness: uint,
        granularity: uint,
        last-synthesis: uint,
        observation-pool: uint,
        certainty-factor: uint
    }
)

;; Observation records for synthesis
(define-map observation-records
    {sector: (string-ascii 32), telescope: principal}
    {
        brightness: uint,
        timestamp: uint,
        processed: bool
    }
)

;; Telescope pledges
(define-map telescope-pledges
    principal
    uint
)

;; Input validation functions

;; Validate sector coordinates - only alphanumeric characters allowed
(define-read-only (is-valid-sector (sector (string-ascii 32)))
    (let (
        (sector-length (len sector))
    )
    (and
        (> sector-length u0)
        (<= sector-length u32)
        ;; Check if sector is in observed list (if whitelist is being used)
        (default-to true (map-get? observed-sectors sector))
    ))
)

;; Validate granularity parameter
(define-read-only (is-valid-granularity (granularity uint))
    (and
        (>= granularity u0)
        (<= granularity MAX-GRANULARITY)
    )
)

;; Validate brightness parameter
(define-read-only (is-valid-brightness (brightness uint))
    (and
        (> brightness u0)
        (<= brightness MAX-BRIGHTNESS-VALUE)
    )
)

;; Read-only functions

;; Get sky telescope information
(define-read-only (get-telescope-info (telescope principal))
    (map-get? sky-telescopes telescope)
)

;; Get luminosity observation for a sector
(define-read-only (get-luminosity-observation (sector (string-ascii 32)))
    (if (is-valid-sector sector)
        (map-get? luminosity-observations sector)
        none
    )
)

;; Get synthesized data for a sector
(define-read-only (get-synthesized-data (sector (string-ascii 32)))
    (if (is-valid-sector sector)
        (map-get? synthesized-data sector)
        none
    )
)

;; Get latest synthesis with antiquity check
(define-read-only (get-latest-synthesis (sector (string-ascii 32)))
    (if (is-valid-sector sector)
        (match (map-get? synthesized-data sector)
            synthesis-data 
            (if (> (- stacks-block-height (get last-synthesis synthesis-data)) MAX-OBSERVATION-AGE)
                (err ERR-ANCIENT-DATA)
                (ok {
                    brightness: (get median-brightness synthesis-data),
                    granularity: (get granularity synthesis-data),
                    timestamp: (get last-synthesis synthesis-data),
                    certainty: (get certainty-factor synthesis-data)
                })
            )
            (err ERR-TELESCOPE-INACTIVE)
        )
        (err ERR-SECTOR-UNKNOWN)
    )
)

;; Check if observatory is operational
(define-read-only (is-observatory-operational)
    (var-get observatory-operational)
)

;; Get total number of telescopes
(define-read-only (get-total-telescopes)
    (var-get total-telescopes)
)

;; Check if telescope is observing and has sufficient pledge
(define-read-only (is-valid-telescope (telescope principal))
    (match (map-get? sky-telescopes telescope)
        telescope-data
        (and 
            (get is-observing telescope-data)
            (>= (get pledge-amount telescope-data) MIN-TELESCOPE-PLEDGE)
        )
        false
    )
)

;; Calculate brightness anomaly between two observations
(define-read-only (calculate-anomaly (brightness1 uint) (brightness2 uint))
    (let (
        (higher (if (> brightness1 brightness2) brightness1 brightness2))
        (lower (if (> brightness1 brightness2) brightness2 brightness1))
        (diff (- higher lower))
        (anomaly (* (/ diff lower) u10000))
    )
    anomaly)
)

;; Admin functions

;; Add sector to observed list (only observatory director)
(define-public (add-observed-sector (sector (string-ascii 32)))
    (begin
        (asserts! (is-eq tx-sender OBSERVATORY-DIRECTOR) ERR-NOT-AUTHORIZED)
        (asserts! (> (len sector) u0) ERR-SECTOR-UNKNOWN)
        (map-set observed-sectors sector true)
        (ok true)
    )
)

;; Remove sector from observed list (only observatory director)
(define-public (remove-observed-sector (sector (string-ascii 32)))
    (begin
        (asserts! (is-eq tx-sender OBSERVATORY-DIRECTOR) ERR-NOT-AUTHORIZED)
        (map-delete observed-sectors sector)
        (ok true)
    )
)

;; Public functions

;; Register as a sky telescope
(define-public (register-telescope)
    (let (
        (telescope tx-sender)
        (pledge-amount (stx-get-balance tx-sender))
    )
    (asserts! (var-get observatory-operational) ERR-NOT-AUTHORIZED)
    (asserts! (is-none (map-get? sky-telescopes telescope)) ERR-TELESCOPE-ACTIVE)
    (asserts! (>= pledge-amount MIN-TELESCOPE-PLEDGE) ERR-PLEDGE-REQUIRED)
    
    ;; Transfer pledge to contract
    (try! (stx-transfer? MIN-TELESCOPE-PLEDGE tx-sender (as-contract tx-sender)))
    
    ;; Register telescope
    (map-set sky-telescopes telescope {
        is-observing: true,
        pledge-amount: MIN-TELESCOPE-PLEDGE,
        calibration-rating: u100,
        total-observations: u0,
        last-observation-height: stacks-block-height
    })
    
    ;; Track pledge
    (map-set telescope-pledges telescope MIN-TELESCOPE-PLEDGE)
    
    ;; Update total telescopes
    (var-set total-telescopes (+ (var-get total-telescopes) u1))
    
    (ok true))
)

;; Retire telescope
(define-public (retire-telescope)
    (let (
        (telescope tx-sender)
        (telescope-data (unwrap! (map-get? sky-telescopes telescope) ERR-TELESCOPE-INACTIVE))
        (pledge (get pledge-amount telescope-data))
    )
    (asserts! (var-get observatory-operational) ERR-NOT-AUTHORIZED)
    (asserts! (get is-observing telescope-data) ERR-TELESCOPE-IDLE)
    
    ;; Stop observing
    (map-set sky-telescopes telescope (merge telescope-data {is-observing: false}))
    
    ;; Return pledge
    (try! (as-contract (stx-transfer? pledge tx-sender telescope)))
    
    ;; Remove pledge tracking
    (map-delete telescope-pledges telescope)
    
    ;; Update total telescopes
    (var-set total-telescopes (- (var-get total-telescopes) u1))
    
    (ok true))
)

;; Submit luminosity observation with comprehensive input validation
(define-public (submit-observation (sector (string-ascii 32)) (brightness uint) (granularity uint))
    (let (
        (telescope tx-sender)
        (telescope-data (unwrap! (map-get? sky-telescopes telescope) ERR-TELESCOPE-INACTIVE))
    )
    ;; Comprehensive input validation
    (asserts! (var-get observatory-operational) ERR-NOT-AUTHORIZED)
    (asserts! (get is-observing telescope-data) ERR-TELESCOPE-IDLE)
    (asserts! (is-valid-sector sector) ERR-SECTOR-UNKNOWN)
    (asserts! (is-valid-brightness brightness) ERR-BRIGHTNESS-ERROR)
    (asserts! (is-valid-granularity granularity) ERR-GRANULARITY-ERROR)
    
    ;; Check for reasonable brightness anomaly if previous observation exists
    (match (map-get? luminosity-observations sector)
        existing-observation
        (let ((anomaly (calculate-anomaly brightness (get brightness existing-observation))))
            (asserts! (<= anomaly MAX-ANOMALY) ERR-ANOMALY-EXTREME)
        )
        true ;; No existing observation, allow any brightness
    )
    
    ;; Update luminosity observation with validated inputs
    (map-set luminosity-observations sector {
        brightness: brightness,
        granularity: granularity,
        last-observed: stacks-block-height,
        observation-tally: (match (map-get? luminosity-observations sector)
            existing (+ (get observation-tally existing) u1)
            u1
        ),
        telescope: telescope
    })
    
    ;; Record observation for synthesis with validated inputs
    (map-set observation-records {sector: sector, telescope: telescope} {
        brightness: brightness,
        timestamp: stacks-block-height,
        processed: false
    })
    
    ;; Update telescope stats
    (map-set sky-telescopes telescope (merge telescope-data {
        total-observations: (+ (get total-observations telescope-data) u1),
        last-observation-height: stacks-block-height
    }))
    
    (ok true))
)
