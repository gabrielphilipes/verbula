import Foundation

/// The two daily limits of the A4 (door 4). `ReviewSettings` reads them from `UserDefaults`.
public struct ReviewLimits: Sendable, Equatable {
    /// "Cards novos por dia": new words that may be started on one day.
    public var newCardsPerDay: Int
    /// "Revisões por dia": answers to cards in `.review` that one day may take.
    public var reviewsPerDay: Int

    public init(newCardsPerDay: Int, reviewsPerDay: Int) {
        self.newCardsPerDay = newCardsPerDay
        self.reviewsPerDay = reviewsPerDay
    }

    /// The A4 defaults: 20 new, 200 reviews (door 4).
    public static let standard = ReviewLimits(newCardsPerDay: 20, reviewsPerDay: 200)
}

/// The cards one day offers, in answer order (criterion 6).
///
/// Every reader of "para hoje" (menu bar icon, P0, sidebar, J1, A2, reminder) asks this type, so they
/// never diverge (criteria 18–22). Inputs are the values of **one** study language: its words as
/// `ReviewItem`s and its `ReviewLogRecord`s; the caller filters by language.
///
/// Rules (criterion 6, Assumptions, door 6):
/// 1. `.learning` / `.relearning` cards, earliest `due` first; they never count against a limit. For the
///    day that contains `now` only those due within `learnAhead` (20 min) of `now` (AD-124, as Anki);
///    for any other day, those due before that day ends.
/// 2. `.review` cards due before the day ends (overdue ones included), earliest `due` (most overdue)
///    first, up to `reviewsPerDay` minus the answers to `.review` cards whose `countsForDay` is that day.
/// 3. New words (no `ReviewCard`), oldest `createdAt` first, up to `newCardsPerDay` minus the words whose
///    **first** log has `countsForDay` on that day.
///
/// The queue of a later day ("Amanhã vencem…", "Adiantar a revisão de amanhã", the reminder's 7 days)
/// uses the cards as they are now, without future answers (criterion 38).
public struct ReviewQueue: Sendable, Equatable {
    /// Local midnight of the day this queue belongs to; answers taken from it get `countsForDay` = `day`.
    public let day: Date
    /// Word IDs in the order the session shows them.
    public let wordIDs: [UUID]
    /// Cards in `.learning` or `.relearning` (rule 1).
    public let learningCount: Int
    /// Cards in `.review` (rule 2).
    public let reviewCount: Int
    /// New words (rule 3), "palavras novas" on the J1 start.
    public let newCount: Int

    public init(day: Date, wordIDs: [UUID], learningCount: Int, reviewCount: Int, newCount: Int) {
        self.day = day
        self.wordIDs = wordIDs
        self.learningCount = learningCount
        self.reviewCount = reviewCount
        self.newCount = newCount
    }

    /// "<n> cards para hoje".
    public var count: Int { wordIDs.count }
    public var isEmpty: Bool { wordIDs.isEmpty }
    /// "revisões" on the J1 start: every card that is not new (learning, relearning and review).
    public var reviewsCount: Int { learningCount + reviewCount }
    /// "minutos" on the J1 start: cards × 25 s rounded up, at least 1; 0 for an empty queue (Assumptions).
    public var estimatedMinutes: Int {
        guard count > 0 else { return 0 }
        return max(1, (count * Self.secondsPerCard + 59) / 60)
    }

    /// How far ahead a learning card joins the current day's queue (AD-124, Anki's "learn ahead limit").
    public static let learnAhead: TimeInterval = 20 * 60

    /// Seconds per card used by `estimatedMinutes` (Assumptions: 12 cards ≈ 5 minutes).
    public static let secondsPerCard = 25

    // MARK: - Building

    /// The queue of the local day that contains `day`.
    public static func forDay(
        _ day: Date,
        items: [ReviewItem],
        logs: [ReviewLogRecord],
        limits: ReviewLimits,
        calendar: Calendar,
        now: Date? = nil
    ) -> ReviewQueue {
        let start = calendar.startOfDay(for: day)
        let end = nextMidnight(after: start, calendar: calendar)
        // AD-124: on the current day a learning card waits until it is (almost) due.
        let learningEnd: Date = {
            guard let now, calendar.startOfDay(for: now) == start else { return end }
            return min(end, now.addingTimeInterval(learnAhead))
        }()

        var learning: [(ReviewItem, ReviewCard)] = []
        var reviews: [(ReviewItem, ReviewCard)] = []
        var new: [ReviewItem] = []
        for item in items {
            guard let card = item.card, card.state != .new else {
                new.append(item)
                continue
            }
            if card.state == .review {
                if card.due < end { reviews.append((item, card)) }
            } else if card.due <= learningEnd {
                learning.append((item, card))
            }
        }

        let byDue: ((ReviewItem, ReviewCard), (ReviewItem, ReviewCard)) -> Bool = { lhs, rhs in
            if lhs.1.due != rhs.1.due { return lhs.1.due < rhs.1.due }
            return byCreation(lhs.0, rhs.0)
        }
        learning.sort(by: byDue)
        reviews.sort(by: byDue)
        new.sort(by: byCreation)

        let counted = countedAnswers(on: start, logs: logs, calendar: calendar)
        let reviewRoom = max(0, limits.reviewsPerDay - counted.reviews)
        let newRoom = max(0, limits.newCardsPerDay - counted.newStarted)
        let takenReviews = reviews.prefix(reviewRoom)
        let takenNew = new.prefix(newRoom)

        return ReviewQueue(
            day: start,
            wordIDs: learning.map(\.0.id) + takenReviews.map(\.0.id) + takenNew.map(\.id),
            learningCount: learning.count,
            reviewCount: takenReviews.count,
            newCount: takenNew.count
        )
    }

    /// Today's queue (the J1 start and the session).
    public static func today(
        items: [ReviewItem], logs: [ReviewLogRecord], limits: ReviewLimits, calendar: Calendar, now: Date
    ) -> ReviewQueue {
        forDay(now, items: items, logs: logs, limits: limits, calendar: calendar, now: now)
    }

    /// Tomorrow's queue: "Amanhã vencem <k> cards" (criteria 17, 44) and the "Adiantar a revisão de amanhã"
    /// session (AD-118), which includes tomorrow's new words and consumes tomorrow's limits because its
    /// answers carry `countsForDay` = `day` (tomorrow).
    public static func tomorrow(
        items: [ReviewItem], logs: [ReviewLogRecord], limits: ReviewLimits, calendar: Calendar, now: Date
    ) -> ReviewQueue {
        let tomorrow = nextMidnight(after: calendar.startOfDay(for: now), calendar: calendar)
        return forDay(tomorrow, items: items, logs: logs, limits: limits, calendar: calendar)
    }

    /// The single "para hoje" counter (criteria 18–22).
    public static func dueTodayCount(
        items: [ReviewItem], logs: [ReviewLogRecord], limits: ReviewLimits, calendar: Calendar, now: Date
    ) -> Int {
        today(items: items, logs: logs, limits: limits, calendar: calendar, now: now).count
    }

    /// The card count of today and the following days (`days` in total, 7 for the reminder plan), each
    /// computed from the cards as they are now (criterion 38).
    public static func dailyCounts(
        days: Int = 7,
        items: [ReviewItem],
        logs: [ReviewLogRecord],
        limits: ReviewLimits,
        calendar: Calendar,
        now: Date
    ) -> [DayCount] {
        var result: [DayCount] = []
        var day = calendar.startOfDay(for: now)
        for _ in 0..<max(0, days) {
            let queue = forDay(day, items: items, logs: logs, limits: limits, calendar: calendar)
            result.append(DayCount(day: day, count: queue.count))
            day = nextMidnight(after: day, calendar: calendar)
        }
        return result
    }

    /// Cards forecast for one local day.
    public struct DayCount: Sendable, Equatable {
        /// Local midnight.
        public let day: Date
        public let count: Int

        public init(day: Date, count: Int) {
            self.day = day
            self.count = count
        }
    }

    // MARK: - Limits already used

    /// Answers already charged to the day starting at `start`: answers to `.review` cards, and words whose
    /// first answer ever has `countsForDay` on that day.
    static func countedAnswers(
        on start: Date, logs: [ReviewLogRecord], calendar: Calendar
    ) -> (reviews: Int, newStarted: Int) {
        var reviews = 0
        var firstLog: [UUID: ReviewLogRecord] = [:]
        for log in logs {
            if log.stateBefore == .review, calendar.startOfDay(for: log.countsForDay) == start { reviews += 1 }
            if let first = firstLog[log.wordID], first.reviewedAt <= log.reviewedAt { continue }
            firstLog[log.wordID] = log
        }
        let newStarted = firstLog.values.count { calendar.startOfDay(for: $0.countsForDay) == start }
        return (reviews, newStarted)
    }

    /// Local midnight that ends the day starting at `start` (door 6). Falls back to +24 h only if the
    /// calendar cannot add a day.
    static func nextMidnight(after start: Date, calendar: Calendar) -> Date {
        calendar.date(byAdding: .day, value: 1, to: start).map { calendar.startOfDay(for: $0) }
            ?? start.addingTimeInterval(86_400)
    }

    private static func byCreation(_ lhs: ReviewItem, _ rhs: ReviewItem) -> Bool {
        if lhs.createdAt != rhs.createdAt { return lhs.createdAt < rhs.createdAt }
        return lhs.id.uuidString < rhs.id.uuidString
    }
}
