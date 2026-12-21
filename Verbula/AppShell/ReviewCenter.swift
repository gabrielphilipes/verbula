import AppKit
import Foundation
import Observation
import Study
import Translate

/// Phase 3a: the single source every reader of "para hoje" uses (criteria 18–22): the menu bar
/// icon, "Revisar (n)" in P0, the sidebar, J1, A2 and the reminder. It also owns the review clock
/// (`day`), which moves at local midnight, on wake and when a learning card enters the 20 min
/// learn-ahead window (AD-121, AD-124, H4), and the A4 settings (door 4).
///
/// Everything here is observable: SwiftUI views read the computed values directly; AppKit readers
/// use `withObservationTracking` (see `AppShell.observeReviewCounter`).
@MainActor @Observable
final class ReviewCenter {
    @ObservationIgnored let vocabulary: Vocabulary
    @ObservationIgnored let studyLanguages: StudyLanguages
    @ObservationIgnored let settings: ReviewSettings
    @ObservationIgnored let calendar: Calendar
    @ObservationIgnored private let clock: @MainActor () -> Date
    @ObservationIgnored private var tickTask: Task<Void, Never>?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    /// The review clock: "now" as last ticked. Reading it makes a view refresh on every tick.
    private(set) var now: Date
    /// Bumped by `updateSettings` so readers of the limits and the toggles refresh.
    private(set) var settingsRevision = 0

    init(
        vocabulary: Vocabulary,
        studyLanguages: StudyLanguages,
        settings: ReviewSettings = ReviewSettings(),
        calendar: Calendar = .autoupdatingCurrent,
        clock: @escaping @MainActor () -> Date = { Date() }
    ) {
        self.vocabulary = vocabulary
        self.studyLanguages = studyLanguages
        self.settings = settings
        self.calendar = calendar
        self.clock = clock
        now = clock()
    }

    /// Starts the midnight / wake / clock / time zone / learn-ahead ticks. Call once at launch.
    func start() {
        let center = NSWorkspace.shared.notificationCenter
        observers.append(center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) {
            [weak self] _ in MainActor.assumeIsolated { self?.tick() }
        })
        observers.append(NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) {
            [weak self] _ in MainActor.assumeIsolated { self?.tick() }
        })
        observers.append(NotificationCenter.default.addObserver(forName: .NSSystemClockDidChange, object: nil, queue: .main) {
            [weak self] _ in MainActor.assumeIsolated { self?.tick() }
        })
        // `calendar` is `autoupdatingCurrent`: a new time zone moves local midnight, so tick again.
        observers.append(NotificationCenter.default.addObserver(forName: .NSSystemTimeZoneDidChange, object: nil, queue: .main) {
            [weak self] _ in MainActor.assumeIsolated { self?.tick() }
        })
        observeChanges()
        tick()
    }

    /// A write (an answer, a saved or deleted word) or another active language can move the next tick.
    private func observeChanges() {
        withObservationTracking {
            _ = vocabulary.revision
            _ = studyLanguages.active
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.tick()
                self?.observeChanges()
            }
        }
    }

    /// Moves the clock to the real time and schedules the next tick: the next midnight, or the moment
    /// a learning card enters today's queue, whichever comes first.
    func tick() {
        now = clock()
        tickTask?.cancel()
        let wait = max(1, nextChange().timeIntervalSince(now))
        tickTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled else { return }
            self?.tick()
        }
    }

    // MARK: - Reads (active study language only, AD-112)

    var day: ReviewDay { ReviewDay(now: now, calendar: calendar) }

    var activeLanguageID: UUID? { studyLanguages.active?.id }

    var limits: ReviewLimits {
        _ = settingsRevision
        return ReviewLimits(newCardsPerDay: settings.newCardsPerDay, reviewsPerDay: settings.reviewsPerDay)
    }

    /// The stored state of the active language, as persisted.
    func snapshot(studyLanguageID: UUID) -> ReviewSnapshot {
        ReviewSnapshot(
            items: vocabulary.reviewItems(studyLanguageID: studyLanguageID),
            logs: vocabulary.reviewLogs(studyLanguageID: studyLanguageID),
            limits: limits
        )
    }

    /// Today's queue of the active language; `nil` without one.
    var todayQueue: ReviewQueue? {
        guard let id = activeLanguageID else { return nil }
        _ = vocabulary.revision
        let state = snapshot(studyLanguageID: id)
        return ReviewQueue.today(items: state.items, logs: state.logs, limits: state.limits, calendar: calendar, now: now)
    }

    /// Tomorrow's queue: "Amanhã vencem…" and "Adiantar a revisão de amanhã" (AD-118).
    var tomorrowQueue: ReviewQueue? {
        guard let id = activeLanguageID else { return nil }
        _ = vocabulary.revision
        let state = snapshot(studyLanguageID: id)
        return ReviewQueue.tomorrow(items: state.items, logs: state.logs, limits: state.limits, calendar: calendar, now: now)
    }

    /// The one "para hoje" counter (criteria 18–22).
    var dueTodayCount: Int { todayQueue?.count ?? 0 }

    /// "<n> para hoje" of any study language (A2 lists every language, criterion 21).
    func dueTodayCount(studyLanguageID: UUID) -> Int {
        _ = vocabulary.revision
        let state = snapshot(studyLanguageID: studyLanguageID)
        return ReviewQueue.dueTodayCount(items: state.items, logs: state.logs, limits: state.limits, calendar: calendar, now: now)
    }

    /// The card counts of today and the next 6 days, for the reminder plan (criterion 38).
    func dailyCounts(studyLanguageID: UUID) -> [Int] {
        _ = vocabulary.revision
        let state = snapshot(studyLanguageID: studyLanguageID)
        return ReviewQueue.dailyCounts(items: state.items, logs: state.logs, limits: state.limits, calendar: calendar, now: now)
            .map(\.count)
    }

    // MARK: - Sessions

    /// A session over `queue` (today's, tomorrow's to review ahead) or over the "errei" words.
    func makeSession(wordIDs: [UUID], countsForDay: Date, studyLanguageID: UUID) -> ReviewSession {
        // Criterion 32: the A4 retention is read on every draw, so a change mid-session applies to the
        // next cards (the card on the back keeps the intervals drawn when it was revealed).
        let scheduler = CurrentRetentionScheduler(settings: settings)
        let vocabulary = vocabulary
        let clock = clock
        return ReviewSession(
            wordIDs: wordIDs,
            countsForDay: countsForDay,
            studyLanguageID: studyLanguageID,
            calendar: calendar,
            scheduler: scheduler,
            now: clock,
            snapshot: { [weak self] in
                self?.snapshot(studyLanguageID: studyLanguageID)
                    ?? ReviewSnapshot(items: [], logs: [], limits: .standard)
            },
            persist: { wordID, card, log in try vocabulary.answer(wordID: wordID, card: card, log: log) }
        )
    }

    func makeSession(queue: ReviewQueue, studyLanguageID: UUID) -> ReviewSession {
        makeSession(wordIDs: queue.wordIDs, countsForDay: queue.day, studyLanguageID: studyLanguageID)
    }

    // MARK: - Settings (door 4)

    /// Writes A4 / A1 / O5 settings and refreshes every reader.
    func updateSettings(_ change: (ReviewSettings) -> Void) {
        change(settings)
        settingsRevision += 1
    }

    // MARK: - Private

    /// The next moment today's queue can change without a write: midnight, or a learning card of the
    /// active language reaching `due - learnAhead`.
    private func nextChange() -> Date {
        let midnight = day.nextMidnight
        guard let id = activeLanguageID else { return midnight }
        let horizon = now.addingTimeInterval(ReviewQueue.learnAhead)
        let next = vocabulary.reviewItems(studyLanguageID: id)
            .compactMap(\.card)
            .filter { $0.state == .learning || $0.state == .relearning }
            .map(\.due)
            .filter { $0 > horizon }
            .min()
            .map { $0.addingTimeInterval(-ReviewQueue.learnAhead) }
        return min(midnight, next ?? midnight)
    }
}

/// FSRS with the desired retention as stored now (A4), read on each call (criterion 32).
private struct CurrentRetentionScheduler: CardScheduler {
    let settings: ReviewSettings

    func next(_ card: ReviewCard?, rating: ReviewRating, now: Date) -> ReviewCard {
        FSRSScheduler(desiredRetention: settings.desiredRetention).next(card, rating: rating, now: now)
    }
}
