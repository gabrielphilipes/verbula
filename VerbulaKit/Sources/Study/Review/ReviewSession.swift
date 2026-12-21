import Foundation
import Observation

/// The current review state of one study language, as stored: its words, its logs and the A4 limits.
/// `ReviewSession` reads it before each answer (for the card to schedule and for `clearedQueue`) and at
/// the end (for "Amanhã vencem <k> cards").
public struct ReviewSnapshot: Sendable, Equatable {
    public var items: [ReviewItem]
    public var logs: [ReviewLogRecord]
    public var limits: ReviewLimits

    public init(items: [ReviewItem], logs: [ReviewLogRecord], limits: ReviewLimits) {
        self.items = items
        self.logs = logs
        self.limits = limits
    }
}

/// The J1 end screen (criterion 17).
public struct ReviewSessionSummary: Sendable, Equatable {
    /// "<n> cards revisados": answers saved in this session.
    public let reviewedCount: Int
    /// The count of each answer; every rating is present (0 when unused).
    public let ratingCounts: [ReviewRating: Int]
    /// "<p>% de acerto": non-"Errei" answers / all answers, rounded (AD-113); `nil` with no answers.
    public let accuracyPercent: Int?
    /// "<m> min": session duration rounded, at least 1.
    public let minutes: Int
    /// "Amanhã vencem <k> cards": tomorrow's queue with the limits, after the last answer.
    public let tomorrowDueCount: Int
    /// "Revisar os <e> que errei": words answered "Errei", in answer order (AD-115, criterion 43).
    public let missedWordIDs: [UUID]

    public init(
        reviewedCount: Int, ratingCounts: [ReviewRating: Int], accuracyPercent: Int?, minutes: Int,
        tomorrowDueCount: Int, missedWordIDs: [UUID]
    ) {
        self.reviewedCount = reviewedCount
        self.ratingCounts = ratingCounts
        self.accuracyPercent = accuracyPercent
        self.minutes = minutes
        self.tomorrowDueCount = tomorrowDueCount
        self.missedWordIDs = missedWordIDs
    }

    public func count(of rating: ReviewRating) -> Int { ratingCounts[rating] ?? 0 }
}

/// One J1 focus session over a fixed queue (criteria 13–17, 43, 45, 48; AD-115).
///
/// It is a `@MainActor @Observable` class rather than a struct because the view, the key handlers and the
/// buttons must all act on **one** session: the "already answered this position" guard (criterion 15) only
/// works if a double click and a repeated key reach the same instance, and SwiftUI must observe `phase`,
/// `position` and `saveFailed` change after each answer. All of it runs on the main actor, like
/// `Vocabulary`, so the persist closure (a `ModelContext` save) is synchronous and cannot interleave.
///
/// Flow: `.front` → `reveal()` → `.back` → `answer(_:at:)` → saved: next card on `.front` (or `.finished`
/// with `summary`); failed: stays on `.back` with `saveFailed` (criterion 16).
@MainActor @Observable
public final class ReviewSession {
    public enum Phase: Sendable, Equatable {
        case front
        case back
        case finished
    }

    public enum AnswerOutcome: Sendable, Equatable {
        /// Persisted; the session moved on.
        case saved
        /// The persist closure threw; nothing moved, the back stays with `saveFailed` (criterion 16).
        case failed
        /// Not on the back, already answered, a save in progress, or a stale position (criteria 13, 15).
        case ignored
        /// The word no longer exists (deleted in the J2); it was dropped without writing (criterion 48).
        case skipped
        /// The local day moved past the day the session started on (midnight, wake, a clock or time
        /// zone change): its `countsForDay` is stale, so nothing is written and the app must end it.
        case expired
    }

    public typealias Persist = @MainActor (_ wordID: UUID, _ card: ReviewCard, _ log: ReviewLogRecord) throws -> Void

    /// The fixed queue (AD-115); only shrinks when a word is deleted (criterion 48).
    public private(set) var wordIDs: [UUID]
    /// Index of the card on screen; "<position + 1> de <total>".
    public private(set) var position = 0
    public private(set) var phase: Phase
    /// The last answer could not be saved: "Não foi possível salvar a resposta. Tente de novo."
    public private(set) var saveFailed = false
    /// A save is running; answers are ignored meanwhile.
    public private(set) var isSaving = false
    /// Set when the session finishes.
    public private(set) var summary: ReviewSessionSummary?

    /// Day whose limits and queue the answers consume: today, or tomorrow when reviewing ahead (AD-118).
    public let countsForDay: Date
    public let studyLanguageID: UUID
    /// Local midnight of the day the session started on. `countsForDay` is only valid on that day.
    public let startedOnDay: Date

    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let scheduler: any CardScheduler
    @ObservationIgnored private let now: @MainActor () -> Date
    @ObservationIgnored private let snapshot: @MainActor () -> ReviewSnapshot
    @ObservationIgnored private let persist: Persist
    @ObservationIgnored private let startedAt: Date
    @ObservationIgnored private var cardShownAt: Date
    @ObservationIgnored private var ratings: [ReviewRating] = []
    @ObservationIgnored private var missed: [UUID] = []
    /// The card on the back and what each answer gives it, drawn once by `reveal()` (one scheduler call
    /// per rating, fuzz included), so the interval on each button is the one saved (criterion 12).
    @ObservationIgnored private var revealed: Revealed?

    private struct Revealed {
        let wordID: UUID
        let before: ReviewCard?
        let at: Date
        let next: [ReviewRating: ReviewCard]
    }

    /// - Parameters:
    ///   - wordIDs: the fixed queue (`ReviewQueue.wordIDs`, or the "errei" words of a summary).
    ///   - countsForDay: local midnight the answers count for (`ReviewQueue.day`).
    ///   - snapshot: the stored state of the language **as persisted**; read before each answer and at the end.
    ///   - persist: writes the new card and the log in one save; throwing means nothing was written.
    public init(
        wordIDs: [UUID],
        countsForDay: Date,
        studyLanguageID: UUID,
        calendar: Calendar,
        scheduler: any CardScheduler,
        now: @escaping @MainActor () -> Date,
        snapshot: @escaping @MainActor () -> ReviewSnapshot,
        persist: @escaping Persist
    ) {
        var seen = Set<UUID>()
        self.wordIDs = wordIDs.filter { seen.insert($0).inserted }
        self.countsForDay = calendar.startOfDay(for: countsForDay)
        self.studyLanguageID = studyLanguageID
        self.calendar = calendar
        self.scheduler = scheduler
        self.now = now
        self.snapshot = snapshot
        self.persist = persist
        let start = now()
        startedAt = start
        startedOnDay = calendar.startOfDay(for: start)
        cardShownAt = start
        phase = .front
        if self.wordIDs.isEmpty { finish() }
    }

    /// A session over a day's queue: today's, or tomorrow's to review ahead (AD-118).
    public convenience init(
        queue: ReviewQueue,
        studyLanguageID: UUID,
        calendar: Calendar,
        scheduler: any CardScheduler,
        now: @escaping @MainActor () -> Date,
        snapshot: @escaping @MainActor () -> ReviewSnapshot,
        persist: @escaping Persist
    ) {
        self.init(
            wordIDs: queue.wordIDs, countsForDay: queue.day, studyLanguageID: studyLanguageID, calendar: calendar,
            scheduler: scheduler, now: now, snapshot: snapshot, persist: persist)
    }

    /// "<n>" of "<i> de <n>".
    public var total: Int { wordIDs.count }
    /// The word on screen; `nil` once finished.
    public var currentWordID: UUID? { phase == .finished ? nil : wordIDs[position] }

    /// The local day moved past `startedOnDay`: the session's answers would count for a stale day.
    /// The app ends the session when this turns true (on the review clock's tick).
    public var isExpired: Bool {
        calendar.startOfDay(for: now()) > startedOnDay
    }

    /// Space or "Mostrar resposta" (criterion 11). Does nothing off the front. Draws the card each
    /// answer would give, once; the buttons show them and `answer` saves the chosen one (criterion 12).
    public func reveal() {
        guard phase == .front, let wordID = currentWordID else { return }
        let before = snapshot().items.first { $0.id == wordID }?.card
        let at = now()
        var next: [ReviewRating: ReviewCard] = [:]
        for rating in ReviewRating.allCases {
            next[rating] = scheduler.next(before, rating: rating, now: at)
        }
        revealed = Revealed(wordID: wordID, before: before, at: at, next: next)
        phase = .back
    }

    /// The card `rating` gives the card on the back, as drawn by `reveal()`: the interval on each
    /// button (criterion 12). Reading it again never draws again. `nil` off the back.
    public func preview(_ rating: ReviewRating) -> ReviewCard? {
        guard phase == .back, let revealed, revealed.wordID == currentWordID else { return nil }
        return revealed.next[rating]
    }

    /// Answers the card at `position` (the index the UI showed). Only the first answer of a position on
    /// the back is written (criteria 13, 15); the session advances only after `persist` succeeds (16).
    @discardableResult
    public func answer(_ rating: ReviewRating, at position: Int) -> AnswerOutcome {
        guard phase == .back, !isSaving, position == self.position, let wordID = currentWordID else {
            return .ignored
        }
        guard !isExpired else { return .expired }
        let state = snapshot()
        guard let index = state.items.firstIndex(where: { $0.id == wordID }) else {
            removeCurrent()
            return .skipped
        }

        let answeredAt = now()
        let before = state.items[index].card
        let card = card(for: rating, wordID: wordID, before: before, at: answeredAt)
        let draft = log(wordID: wordID, rating: rating, before: before, at: answeredAt, cleared: false)
        var after = state
        after.items[index] = ReviewItem(id: wordID, createdAt: state.items[index].createdAt, card: card)
        after.logs.append(draft)
        let cleared = ReviewQueue.forDay(
            countsForDay, items: after.items, logs: after.logs, limits: after.limits, calendar: calendar,
            now: answeredAt
        ).isEmpty
        let record = log(wordID: wordID, rating: rating, before: before, at: answeredAt, cleared: cleared)

        isSaving = true
        defer { isSaving = false }
        do {
            try persist(wordID, card, record)
        } catch {
            saveFailed = true
            return .failed
        }

        saveFailed = false
        ratings.append(rating)
        if rating == .again { missed.append(wordID) }
        advance()
        return .saved
    }

    /// Drops the words that no longer exist (deleted in the J2 during the session, criterion 48). If the
    /// card on screen is gone, the next one appears on its front.
    public func dropMissingWords(keeping existing: Set<UUID>) {
        guard phase != .finished else { return }
        let current = wordIDs[position]
        let removedBefore = wordIDs[..<position].count { !existing.contains($0) }
        wordIDs.removeAll { !existing.contains($0) }
        position -= removedBefore
        if !existing.contains(current) { showCard(at: position) }
    }

    // MARK: - Private

    /// The card drawn at `reveal()` for `rating`, moved to the answer time so its interval stays the one
    /// on the button. Drawn again only if the stored card changed since the reveal.
    private func card(for rating: ReviewRating, wordID: UUID, before: ReviewCard?, at date: Date) -> ReviewCard {
        guard let revealed, revealed.wordID == wordID, revealed.before == before,
              let drawn = revealed.next[rating]
        else { return scheduler.next(before, rating: rating, now: date) }
        let shift = date.timeIntervalSince(revealed.at)
        var card = drawn
        card.due = drawn.due.addingTimeInterval(shift)
        card.lastReview = drawn.lastReview.map { _ in date }
        return card
    }

    private func log(
        wordID: UUID, rating: ReviewRating, before: ReviewCard?, at date: Date, cleared: Bool
    ) -> ReviewLogRecord {
        ReviewLogRecord(
            wordID: wordID,
            studyLanguageID: studyLanguageID,
            rating: rating,
            stateBefore: before?.state ?? .new,
            reviewedAt: date,
            countsForDay: countsForDay,
            clearedQueue: cleared,
            durationSeconds: max(0, date.timeIntervalSince(cardShownAt))
        )
    }

    private func advance() { showCard(at: position + 1) }

    private func removeCurrent() {
        wordIDs.remove(at: position)
        showCard(at: position)
    }

    private func showCard(at index: Int) {
        guard index < wordIDs.count else {
            finish()
            return
        }
        position = index
        phase = .front
        revealed = nil
        saveFailed = false
        cardShownAt = now()
    }

    private func finish() {
        let end = now()
        position = max(0, wordIDs.count - 1)
        phase = .finished
        revealed = nil
        let state = snapshot()
        var counts = Dictionary(uniqueKeysWithValues: ReviewRating.allCases.map { ($0, 0) })
        for rating in ratings { counts[rating, default: 0] += 1 }
        let correct = ratings.count { $0 != .again }
        summary = ReviewSessionSummary(
            reviewedCount: ratings.count,
            ratingCounts: counts,
            accuracyPercent: ratings.isEmpty
                ? nil : Int((Double(correct) * 100 / Double(ratings.count)).rounded(.toNearestOrAwayFromZero)),
            minutes: max(1, Int((end.timeIntervalSince(startedAt) / 60).rounded(.toNearestOrAwayFromZero))),
            tomorrowDueCount: ReviewQueue.tomorrow(
                items: state.items, logs: state.logs, limits: state.limits, calendar: calendar, now: end
            ).count,
            missedWordIDs: missed
        )
    }
}
