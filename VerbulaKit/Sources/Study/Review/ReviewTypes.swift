import Foundation

// Shared value types of phase 3a (plan: .specs/features/phase-3a-review/plan.md).
// The stored models (`ReviewState`, `ReviewLog`, SchemaV4) map to and from these; the rules
// (`FSRSScheduler`, `ReviewQueue`, `ReviewSession`, `ReviewStatus`, `StudyStats`) only see these.

/// An answer, with the py-fsrs `Rating` values (door 2).
public enum ReviewRating: Int, Sendable, CaseIterable, Codable, Comparable {
    case again = 1  // "Errei"
    case hard = 2   // "Difícil"
    case good = 3   // "Bom"
    case easy = 4   // "Fácil"

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// The FSRS state of a card, with the py-fsrs `State` values and 0 for a new card (door 2).
public enum ReviewCardState: Int, Sendable, CaseIterable, Codable {
    case new = 0         // "Nova": no `ReviewState` stored (door 1)
    case learning = 1    // "Aprendendo"
    case review = 2      // "Em revisão"
    case relearning = 3  // "Reaprendendo"
}

/// Value copy of a stored `ReviewState` (door 1). A word without one is new and due today.
public struct ReviewCard: Sendable, Equatable, Codable {
    /// `.learning`, `.review` or `.relearning`; never `.new` (a new card has no `ReviewCard`).
    public var state: ReviewCardState
    /// Learning or relearning step index; `nil` in review.
    public var step: Int?
    public var stability: Double?
    public var difficulty: Double?
    public var due: Date
    public var lastReview: Date?

    public init(
        state: ReviewCardState,
        step: Int?,
        stability: Double?,
        difficulty: Double?,
        due: Date,
        lastReview: Date?
    ) {
        self.state = state
        self.step = step
        self.stability = stability
        self.difficulty = difficulty
        self.due = due
        self.lastReview = lastReview
    }
}

/// Computes the next card for an answer (door 3). `card == nil` means a new card.
/// `FSRSScheduler` is the implementation; tests may use a stub.
public protocol CardScheduler: Sendable {
    func next(_ card: ReviewCard?, rating: ReviewRating, now: Date) -> ReviewCard
}

/// Value copy of a stored `ReviewLog` (door 2).
public struct ReviewLogRecord: Sendable, Equatable {
    public let wordID: UUID
    public let studyLanguageID: UUID
    public let rating: ReviewRating
    public let stateBefore: ReviewCardState
    public let reviewedAt: Date
    /// Local midnight of the day whose limits and queue this answer consumes (today, or tomorrow when reviewing ahead).
    public let countsForDay: Date
    /// This answer left the queue of `countsForDay` at 0 (AD-114).
    public let clearedQueue: Bool
    public let durationSeconds: Double?

    public init(
        wordID: UUID,
        studyLanguageID: UUID,
        rating: ReviewRating,
        stateBefore: ReviewCardState,
        reviewedAt: Date,
        countsForDay: Date,
        clearedQueue: Bool,
        durationSeconds: Double?
    ) {
        self.wordID = wordID
        self.studyLanguageID = studyLanguageID
        self.rating = rating
        self.stateBefore = stateBefore
        self.reviewedAt = reviewedAt
        self.countsForDay = countsForDay
        self.clearedQueue = clearedQueue
        self.durationSeconds = durationSeconds
    }
}

/// What the queue needs to know about one word of the active study language.
public struct ReviewItem: Sendable, Equatable, Identifiable {
    public let id: UUID  // the `WordEntry.id`
    public let createdAt: Date
    /// `nil` = "Nova" (door 1).
    public let card: ReviewCard?

    public init(id: UUID, createdAt: Date, card: ReviewCard?) {
        self.id = id
        self.createdAt = createdAt
        self.card = card
    }
}
