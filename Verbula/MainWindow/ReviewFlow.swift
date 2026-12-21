import Foundation
import Observation
import Study

/// The J1 state machine (phase 3a plan, Shape): the start screen (`Inicio`, `EmDia` or the empty
/// state, read live from `ReviewCenter`) or one focus session (`Sessao`: front, back, end).
///
/// Owned by `MainWindowController`, so the window's key monitor (↩, Space, 1–4, Esc, criterion 61)
/// and the view act on the same session. The session's queue is fixed when it starts (AD-115,
/// AD-124); the start screen keeps reading `ReviewCenter.todayQueue`.
@MainActor @Observable
final class ReviewFlow {
    /// The keys J1 answers to (criteria 3, 5, 11, 13, 17, 47, 61).
    enum Key: Equatable {
        case returnKey
        case space
        case escape
        case answer(ReviewRating)
    }

    /// The focus session on screen; `nil` on the start screen.
    private(set) var session: ReviewSession?

    @ObservationIgnored let reviews: ReviewCenter

    init(reviews: ReviewCenter) {
        self.reviews = reviews
        observeDay()
    }

    /// A session lives on the day it started on: its `countsForDay` (today, or tomorrow when reviewing
    /// ahead) is only right that day. When the review clock ticks (midnight, wake, a clock or time zone
    /// change) onto a later day, the session ends and J1 shows its start screen with the new day's queue.
    /// `ReviewSession.answer` also refuses a late answer (`.expired`) in case the tick lags.
    private func observeDay() {
        withObservationTracking {
            _ = reviews.now
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.endIfExpired()
                self?.observeDay()
            }
        }
    }

    private func endIfExpired() {
        if session?.isExpired == true { exit() }
    }

    /// Criterion 5: the sidebar collapses while a session (or its end screen) is on screen.
    var isFocused: Bool { session != nil }

    /// Assumptions, criterion 48: answers are never taken while the vocabulary lives only in memory.
    var canSave: Bool { reviews.vocabulary.isPersistent }

    /// "Começar em foco" (and ↩) works: today's queue has cards and they can be saved.
    var canStartToday: Bool {
        canSave && !(reviews.todayQueue?.isEmpty ?? true)
    }

    /// "Adiantar a revisão de amanhã" works: tomorrow's queue has cards (criterion 44).
    var canReviewAhead: Bool {
        canSave && !(reviews.tomorrowQueue?.isEmpty ?? true)
    }

    // MARK: - Transitions

    /// `Inicio --> Sessao` ("Começar em foco", ↩): today's queue as it is now (criterion 5).
    func startToday() {
        guard canStartToday, let id = reviews.activeLanguageID, let queue = reviews.todayQueue else { return }
        session = reviews.makeSession(queue: queue, studyLanguageID: id)
    }

    /// `EmDia --> Sessao` ("Adiantar a revisão de amanhã"): tomorrow's queue, counting for tomorrow (AD-118).
    func startAhead() {
        guard canReviewAhead, let id = reviews.activeLanguageID, let queue = reviews.tomorrowQueue else { return }
        session = reviews.makeSession(queue: queue, studyLanguageID: id)
    }

    /// `Fim --> Sessao` ("Revisar os <e> que errei"): only the "Errei" words, in answer order, counting
    /// for today (criterion 43, AD-115).
    func startMissed() {
        guard canSave, let session, let missed = session.summary?.missedWordIDs, !missed.isEmpty else { return }
        self.session = reviews.makeSession(
            wordIDs: missed, countsForDay: reviews.day.start, studyLanguageID: session.studyLanguageID
        )
    }

    /// `Sessao --> Inicio` (Esc, "Sair do foco", another study language or section) and
    /// `Fim --> Inicio | EmDia` ("Concluir"). The answers given stay saved (criterion 47).
    func exit() {
        session = nil
    }

    /// Criterion 48: a word deleted in the J2 during the session is skipped.
    func dropMissingWords() {
        guard let session else { return }
        let existing = Set(reviews.vocabulary.reviewItems(studyLanguageID: session.studyLanguageID).map(\.id))
        session.dropMissingWords(keeping: existing)
    }

    /// 1–4 or an answer button on the back. An answer refused because the day moved ends the session.
    func answer(_ rating: ReviewRating, at position: Int) {
        guard let session else { return }
        if session.answer(rating, at: position) == .expired { exit() }
    }

    // MARK: - Keys

    /// Handles a key pressed in the main window while J1 is shown; `false` lets the event go on.
    /// Repeated keys never reach here (criterion 15: `MainWindowController` drops `isARepeat`).
    func handle(_ key: Key) -> Bool {
        guard let session else {
            guard key == .returnKey, canStartToday else { return false }
            startToday()
            return true
        }
        switch (key, session.phase) {
        case (.escape, _):
            exit()
            return true
        case (.space, .front):
            session.reveal()
            return true
        case (.answer(let rating), .back):
            answer(rating, at: session.position)
            return true
        case (.returnKey, .finished):
            exit()
            return true
        default:
            return false
        }
    }
}
