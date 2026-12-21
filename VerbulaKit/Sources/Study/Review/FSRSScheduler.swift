import Foundation

/// Spaced-repetition scheduler: a Swift port of py-fsrs 6.3.4 (FSRS-6) `Scheduler.review_card`
/// (door 3, AD-111; criteria 7, 8, 9, 12).
///
/// Fixed by the plan: the 21 FSRS-6 default parameters, learning steps 1 min and 10 min,
/// relearning step 10 min and a maximum interval of 36500 days. The desired retention comes
/// from Settings > Review (A4). Fuzz is on by default and draws from an injectable source.
///
/// Elapsed time is measured from `lastReview` to the answer, as py-fsrs does: whole days
/// (`timedelta.days`, rounded down) decide between the same-day formula (< 1 day) and the
/// long-term one, and feed the retrievability. Early answers (reviewing ahead, "review the
/// ones I missed") and same-day answers therefore use the real time since the last answer,
/// not the due date.
public struct FSRSScheduler: CardScheduler {
    /// Returns a value in `0..<1`, like Python's `random.random()`.
    public typealias RandomSource = @Sendable () -> Double

    /// FSRS-6 default parameters (py-fsrs `DEFAULT_PARAMETERS`).
    public static let defaultParameters: [Double] = [
        0.212, 1.2931, 2.3065, 8.2956, 6.4133, 0.8334, 3.0194, 0.001, 1.8722, 0.1666, 0.796,
        1.4835, 0.0614, 0.2629, 1.6483, 0.6014, 1.8729, 0.5425, 0.0912, 0.0658, 0.1542,
    ]
    /// The range offered by Settings > Review (A4); other values are clamped to it.
    public static let retentionRange: ClosedRange<Double> = 0.70...0.97
    public static let defaultRetention = 0.90

    public let parameters: [Double]
    public let desiredRetention: Double
    public let learningSteps: [TimeInterval]
    public let relearningSteps: [TimeInterval]
    public let maximumInterval: Int
    public let enableFuzzing: Bool
    private let random: RandomSource

    private let decay: Double
    private let factor: Double

    static let minStability = 0.001
    static let minDifficulty = 1.0
    static let maxDifficulty = 10.0
    static let secondsPerDay: TimeInterval = 86_400

    public init(
        desiredRetention: Double = FSRSScheduler.defaultRetention,
        enableFuzzing: Bool = true,
        random: @escaping RandomSource = { Double.random(in: 0..<1) }
    ) {
        self.parameters = Self.defaultParameters
        self.desiredRetention = min(max(desiredRetention, Self.retentionRange.lowerBound), Self.retentionRange.upperBound)
        self.learningSteps = [60, 600]
        self.relearningSteps = [600]
        self.maximumInterval = 36_500
        self.enableFuzzing = enableFuzzing
        self.random = random
        self.decay = -parameters[20]
        self.factor = pow(0.9, 1 / decay) - 1
    }

    // MARK: - Public API

    /// The card after answering `rating` at `now`. `card == nil` is a new card.
    /// The result is never `.new`.
    public func next(_ card: ReviewCard?, rating: ReviewRating, now: Date) -> ReviewCard {
        schedule(card, rating: rating, now: now, fuzz: enableFuzzing)
    }

    /// What each answer would give right now, for the answer buttons and the J2 detail
    /// (criterion 12). Without fuzz, like Anki's button labels: the label shows the
    /// interval the model computes, and the stored answer may land a few days around it.
    public func previews(_ card: ReviewCard?, now: Date) -> [ReviewRating: ReviewCard] {
        var result: [ReviewRating: ReviewCard] = [:]
        for rating in ReviewRating.allCases {
            result[rating] = schedule(card, rating: rating, now: now, fuzz: false)
        }
        return result
    }

    /// Probability of recalling `card` at `now` (py-fsrs `get_card_retrievability`); 0 for a new card.
    public func retrievability(_ card: ReviewCard?, now: Date) -> Double {
        guard let card, let lastReview = card.lastReview, let stability = card.stability else { return 0 }
        let elapsed = max(0, Self.elapsedDays(from: lastReview, to: now))
        return pow(1 + factor * Double(elapsed) / stability, decay)
    }

    // MARK: - review_card

    private func schedule(_ input: ReviewCard?, rating: ReviewRating, now: Date, fuzz: Bool) -> ReviewCard {
        // A missing card, a `.new` card or one without stability/difficulty is py-fsrs's `Card()`:
        // Learning, step 0, no stability, no difficulty, no last review.
        var state: ReviewCardState
        var step: Int?
        var stability: Double?
        var difficulty: Double?
        var lastReview: Date?
        if let input, input.state != .new, input.stability != nil, input.difficulty != nil {
            state = input.state
            step = input.step
            stability = input.stability
            difficulty = input.difficulty
            lastReview = input.lastReview
        } else {
            state = .learning
            step = 0
            stability = nil
            difficulty = nil
            lastReview = nil
        }

        let daysSinceLastReview = lastReview.map { Self.elapsedDays(from: $0, to: now) }
        let sameDay = daysSinceLastReview.map { $0 < 1 } ?? false
        let r = Double(rating.rawValue)
        var interval: TimeInterval

        func updateMemory() {
            if let s = stability, let d = difficulty {
                if sameDay {
                    stability = shortTermStability(s, rating: rating)
                } else {
                    let retr = retrievability(
                        ReviewCard(state: state, step: step, stability: s, difficulty: d, due: now, lastReview: lastReview),
                        now: now
                    )
                    stability = nextStability(difficulty: d, stability: s, retrievability: retr, rating: rating)
                }
                difficulty = nextDifficulty(d, rating: r)
            } else {
                stability = initialStability(rating)
                difficulty = clampDifficulty(initialDifficulty(r))
            }
        }

        func graduate() -> TimeInterval {
            state = .review
            step = nil
            return Double(nextIntervalDays(stability!)) * Self.secondsPerDay
        }

        switch state {
        case .learning, .relearning:
            updateMemory()
            let steps = state == .learning ? learningSteps : relearningSteps
            let current = step ?? 0
            step = current
            if steps.isEmpty || (current >= steps.count && rating != .again) {
                interval = graduate()
            } else {
                switch rating {
                case .again:
                    step = 0
                    interval = steps[0]
                case .hard:
                    if current == 0 && steps.count == 1 {
                        interval = steps[0] * 1.5
                    } else if current == 0 && steps.count >= 2 {
                        interval = (steps[0] + steps[1]) / 2
                    } else {
                        interval = steps[min(current, steps.count - 1)]
                    }
                case .good:
                    if current + 1 >= steps.count {
                        interval = graduate()
                    } else {
                        step = current + 1
                        interval = steps[current + 1]
                    }
                case .easy:
                    interval = graduate()
                }
            }
        case .review, .new:
            updateMemory()
            if rating == .again && !relearningSteps.isEmpty {
                state = .relearning
                step = 0
                interval = relearningSteps[0]
            } else {
                step = nil
                interval = Double(nextIntervalDays(stability!)) * Self.secondsPerDay
            }
        }

        if fuzz && state == .review {
            interval = fuzzedInterval(interval)
        }

        return ReviewCard(
            state: state,
            step: step,
            stability: stability,
            difficulty: difficulty,
            due: now.addingTimeInterval(interval),
            lastReview: now
        )
    }

    // MARK: - Formulas (py-fsrs private methods)

    /// `timedelta.days`: whole days, rounded toward negative infinity.
    static func elapsedDays(from start: Date, to end: Date) -> Int {
        Int((end.timeIntervalSince(start) / secondsPerDay).rounded(.down))
    }

    private func clampDifficulty(_ difficulty: Double) -> Double {
        min(max(difficulty, Self.minDifficulty), Self.maxDifficulty)
    }

    private func clampStability(_ stability: Double) -> Double {
        max(stability, Self.minStability)
    }

    private func initialStability(_ rating: ReviewRating) -> Double {
        clampStability(parameters[rating.rawValue - 1])
    }

    private func initialDifficulty(_ rating: Double) -> Double {
        parameters[4] - exp(parameters[5] * (rating - 1)) + 1
    }

    func nextIntervalDays(_ stability: Double) -> Int {
        let raw = (stability / factor) * (pow(desiredRetention, 1 / decay) - 1)
        let days = Int(raw.rounded(.toNearestOrEven))  // Python's round()
        return min(max(days, 1), maximumInterval)
    }

    private func shortTermStability(_ stability: Double, rating: ReviewRating) -> Double {
        var increase = exp(parameters[17] * (Double(rating.rawValue) - 3 + parameters[18]))
            * pow(stability, -parameters[19])
        if rating != .again {
            increase = max(increase, 1.0)
        }
        return clampStability(stability * increase)
    }

    private func nextDifficulty(_ difficulty: Double, rating: Double) -> Double {
        let easyInitial = initialDifficulty(Double(ReviewRating.easy.rawValue))
        let delta = -(parameters[6] * (rating - 3))
        let damped = difficulty + (10.0 - difficulty) * delta / 9.0
        let reverted = parameters[7] * easyInitial + (1 - parameters[7]) * damped
        return clampDifficulty(reverted)
    }

    private func nextStability(difficulty: Double, stability: Double, retrievability: Double, rating: ReviewRating) -> Double {
        let next: Double
        if rating == .again {
            let longTerm = parameters[11]
                * pow(difficulty, -parameters[12])
                * (pow(stability + 1, parameters[13]) - 1)
                * exp((1 - retrievability) * parameters[14])
            let shortTerm = stability / exp(parameters[17] * parameters[18])
            next = min(longTerm, shortTerm)
        } else {
            let hardPenalty = rating == .hard ? parameters[15] : 1
            let easyBonus = rating == .easy ? parameters[16] : 1
            next = stability * (
                1 + exp(parameters[8])
                    * (11 - difficulty)
                    * pow(stability, -parameters[9])
                    * (exp((1 - retrievability) * parameters[10]) - 1)
                    * hardPenalty
                    * easyBonus
            )
        }
        return clampStability(next)
    }

    // MARK: - Fuzz

    /// py-fsrs `FUZZ_RANGES`.
    private static let fuzzRanges: [(start: Double, end: Double, factor: Double)] = [
        (2.5, 7.0, 0.15),
        (7.0, 20.0, 0.1),
        (20.0, .infinity, 0.05),
    ]

    /// The days a fuzzed review interval of `intervalDays` can land on (criterion 9);
    /// intervals under 2.5 days are not fuzzed.
    public func fuzzRange(intervalDays: Int) -> ClosedRange<Int> {
        guard Double(intervalDays) >= 2.5 else { return intervalDays...intervalDays }
        var delta = 1.0
        for range in Self.fuzzRanges {
            delta += range.factor * max(min(Double(intervalDays), range.end) - range.start, 0)
        }
        var minIvl = Int((Double(intervalDays) - delta).rounded(.toNearestOrEven))
        var maxIvl = Int((Double(intervalDays) + delta).rounded(.toNearestOrEven))
        minIvl = max(2, minIvl)
        maxIvl = min(maxIvl, maximumInterval)
        minIvl = min(minIvl, maxIvl)
        return minIvl...maxIvl
    }

    func fuzzedInterval(_ interval: TimeInterval) -> TimeInterval {
        let days = Int((interval / Self.secondsPerDay).rounded(.down))
        guard Double(days) >= 2.5 else { return interval }
        let range = fuzzRange(intervalDays: days)
        // Keep an out-of-contract source (1.0 or more, negative) inside the range.
        let draw = min(max(random(), 0), 1.0.nextDown)
        let fuzzed = Int((draw * Double(range.count) + Double(range.lowerBound)).rounded(.down))
        return Double(min(fuzzed, maximumInterval)) * Self.secondsPerDay
    }
}
