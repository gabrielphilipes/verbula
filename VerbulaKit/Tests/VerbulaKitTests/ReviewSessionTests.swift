import Foundation
import Testing
@testable import Study

/// Errei → learning in 1 min, Difícil → learning in 6 min, Bom → review in 1 day, Fácil → review in 4 days.
struct StubCardScheduler: CardScheduler {
    func next(_ card: ReviewCard?, rating: ReviewRating, now: Date) -> ReviewCard {
        let (state, seconds): (ReviewCardState, TimeInterval) = switch rating {
        case .again: (card?.state == .review ? .relearning : .learning, 60)
        case .hard: (.learning, 360)
        case .good: (.review, 86_400)
        case .easy: (.review, 4 * 86_400)
        }
        return ReviewCard(
            state: state, step: state == .review ? nil : 0, stability: 1, difficulty: 5,
            due: now.addingTimeInterval(seconds), lastReview: now)
    }
}

/// An in-memory store standing in for `Vocabulary.answer` and its reads.
@MainActor
final class ReviewStoreStub {
    var items: [ReviewItem]
    var logs: [ReviewLogRecord] = []
    var limits = ReviewLimits.standard
    var failing = false
    var clock: Date = QueueFixture.now

    struct Failure: Error {}

    init(items: [ReviewItem]) { self.items = items }

    var snapshot: ReviewSnapshot { ReviewSnapshot(items: items, logs: logs, limits: limits) }

    func persist(_ wordID: UUID, _ card: ReviewCard, _ log: ReviewLogRecord) throws {
        if failing { throw Failure() }
        guard let index = items.firstIndex(where: { $0.id == wordID }) else { throw Failure() }
        items[index] = ReviewItem(id: wordID, createdAt: items[index].createdAt, card: card)
        logs.append(log)
    }

    func session(_ queue: ReviewQueue) -> ReviewSession {
        ReviewSession(
            queue: queue, studyLanguageID: QueueFixture.language, calendar: QueueFixture.calendar,
            scheduler: StubCardScheduler(), now: { [unowned self] in clock },
            snapshot: { [unowned self] in snapshot },
            persist: { [unowned self] in try persist($0, $1, $2) })
    }

    func todayQueue() -> ReviewQueue {
        ReviewQueue.today(items: items, logs: logs, limits: limits, calendar: QueueFixture.calendar, now: clock)
    }
}

@MainActor
@Suite("Review session: answers, duplicates, failures and summary (3a criteria 13–17, 43, 45, 48)")
struct ReviewSessionTests {
    typealias F = QueueFixture

    private func words(_ n: Int) -> [ReviewItem] {
        (0..<n).map { F.newWord(createdAt: F.date(2024, 12, 1).addingTimeInterval(Double($0))) }
    }

    @Test("1–4 do nothing on the front; reveal then answer writes and shows the next front")
    func frontAndBack() {
        let store = ReviewStoreStub(items: words(2))
        let session = store.session(store.todayQueue())
        #expect(session.phase == .front)
        #expect(session.answer(.good, at: 0) == .ignored)
        #expect(store.logs.isEmpty)

        session.reveal()
        #expect(session.phase == .back)
        store.clock = F.now.addingTimeInterval(7)
        #expect(session.answer(.good, at: 0) == .saved)
        #expect(session.phase == .front)
        #expect(session.position == 1)
        #expect(session.currentWordID == store.items[1].id)

        let log = try! #require(store.logs.first)
        #expect(log.wordID == store.items[0].id)
        #expect(log.stateBefore == .new)
        #expect(log.rating == .good)
        #expect(log.countsForDay == F.today)
        #expect(log.durationSeconds == 7)
        #expect(log.reviewedAt == F.now.addingTimeInterval(7))
        #expect(log.studyLanguageID == F.language)
        #expect(store.items[0].card?.state == .review)
    }

    @Test("a double click, repeated key or stale position writes exactly one log")
    func duplicates() {
        let store = ReviewStoreStub(items: words(3))
        let session = store.session(store.todayQueue())
        session.reveal()
        #expect(session.answer(.good, at: 0) == .saved)
        #expect(session.answer(.good, at: 0) == .ignored)
        #expect(session.answer(.easy, at: 0) == .ignored)
        session.reveal()
        #expect(session.answer(.hard, at: 0) == .ignored)
        #expect(store.logs.count == 1)
        #expect(session.answer(.hard, at: 1) == .saved)
        #expect(store.logs.count == 2)
    }

    @Test("an answer arriving while saving is ignored")
    func answerDuringSave() {
        let store = ReviewStoreStub(items: words(2))
        var session: ReviewSession!
        var nested: ReviewSession.AnswerOutcome?
        session = ReviewSession(
            queue: store.todayQueue(), studyLanguageID: F.language, calendar: F.calendar,
            scheduler: StubCardScheduler(), now: { F.now }, snapshot: { store.snapshot },
            persist: { id, card, log in
                #expect(session.isSaving)
                nested = session.answer(.easy, at: 0)
                try store.persist(id, card, log)
            })
        session.reveal()
        #expect(session.answer(.good, at: 0) == .saved)
        #expect(nested == .ignored)
        #expect(store.logs.count == 1)
        #expect(!session.isSaving)
    }

    @Test("a failed save stays on the back with the error and the buttons still work")
    func failure() {
        let store = ReviewStoreStub(items: words(2))
        let session = store.session(store.todayQueue())
        session.reveal()
        store.failing = true
        #expect(session.answer(.good, at: 0) == .failed)
        #expect(session.phase == .back)
        #expect(session.position == 0)
        #expect(session.saveFailed)
        #expect(store.logs.isEmpty)
        #expect(store.items[0].card == nil)

        store.failing = false
        #expect(session.answer(.good, at: 0) == .saved)
        #expect(!session.saveFailed)
        #expect(session.position == 1)
        #expect(store.logs.count == 1)
    }

    @Test("clearedQueue is true only on the answer that leaves the day's queue at 0")
    func clearedQueue() {
        let items = [F.card(.review, due: F.date(2024, 12, 16)), F.card(.review, due: F.date(2024, 12, 15))]
        let store = ReviewStoreStub(items: items)
        let session = store.session(store.todayQueue())
        session.reveal()
        session.answer(.good, at: 0)
        session.reveal()
        session.answer(.good, at: 1)
        #expect(store.logs.map(\.clearedQueue) == [false, true])
        #expect(store.logs.map(\.stateBefore) == [.review, .review])
    }

    @Test("an Errei that leaves a learning card due today does not clear the queue")
    func againKeepsQueueOpen() {
        let store = ReviewStoreStub(items: [F.card(.review, due: F.date(2024, 12, 16))])
        let session = store.session(store.todayQueue())
        session.reveal()
        session.answer(.again, at: 0)
        #expect(store.logs.map(\.clearedQueue) == [false])
        #expect(store.items[0].card?.state == .relearning)
    }

    @Test("the summary counts answers, accuracy without Errei, minutes, tomorrow and the missed words")
    func summary() {
        // 6 cards: 1 Errei, 1 Difícil, 3 Bom, 1 Fácil → 5/6 = 83% (j1-b-fim, AD-113).
        let store = ReviewStoreStub(items: words(6) + [F.card(.review, due: F.date(2024, 12, 18, 9))])
        let queue = store.todayQueue()
        #expect(queue.count == 6)
        let session = store.session(queue)
        let ratings: [ReviewRating] = [.good, .again, .hard, .good, .easy, .good]
        for (index, rating) in ratings.enumerated() {
            #expect(session.summary == nil)
            store.clock = F.now.addingTimeInterval(Double(index + 1) * 30)
            session.reveal()
            #expect(session.answer(rating, at: index) == .saved)
        }
        #expect(session.phase == .finished)
        #expect(session.currentWordID == nil)
        let summary = try! #require(session.summary)
        #expect(summary.reviewedCount == 6)
        #expect(summary.count(of: .again) == 1)
        #expect(summary.count(of: .hard) == 1)
        #expect(summary.count(of: .good) == 3)
        #expect(summary.count(of: .easy) == 1)
        #expect(summary.accuracyPercent == 83)
        #expect(summary.minutes == 3)
        #expect(summary.missedWordIDs == [store.items[1].id])
        // Tomorrow: the 3 Bom (due in 1 day), the card already due tomorrow, and the Errei/Difícil learning
        // cards (due today, still due tomorrow if not answered) — 3 + 1 + 2.
        #expect(summary.tomorrowDueCount == 6)
        // No answer counted twice, the last one cleared nothing (learning cards still due today).
        #expect(store.logs.count == 6)
        #expect(store.logs.last?.clearedQueue == false)
    }

    @Test("a short session reports at least 1 minute")
    func minimumMinute() {
        let store = ReviewStoreStub(items: words(1))
        let session = store.session(store.todayQueue())
        session.reveal()
        session.answer(.good, at: 0)
        #expect(session.summary?.minutes == 1)
        #expect(session.summary?.accuracyPercent == 100)
    }

    @Test("\"Revisar os que errei\" runs the missed words in answer order and counts for today")
    func missedRound() {
        let store = ReviewStoreStub(items: words(3))
        let first = store.session(store.todayQueue())
        first.reveal(); first.answer(.again, at: 0)
        first.reveal(); first.answer(.good, at: 1)
        first.reveal(); first.answer(.again, at: 2)
        let missed = try! #require(first.summary?.missedWordIDs)
        #expect(missed == [store.items[0].id, store.items[2].id])

        store.clock = F.now.addingTimeInterval(120)
        let round = ReviewSession(
            wordIDs: missed, countsForDay: F.now, studyLanguageID: F.language, calendar: F.calendar,
            scheduler: StubCardScheduler(), now: { store.clock }, snapshot: { store.snapshot },
            persist: { try store.persist($0, $1, $2) })
        #expect(round.total == 2)
        round.reveal(); round.answer(.good, at: 0)
        round.reveal(); round.answer(.good, at: 1)
        let roundLogs = store.logs.suffix(2)
        #expect(roundLogs.map(\.wordID) == missed)
        #expect(roundLogs.map(\.stateBefore) == [.learning, .learning])
        #expect(roundLogs.allSatisfy { $0.countsForDay == F.today })
        #expect(roundLogs.last?.clearedQueue == true)
    }

    @Test("reviewing ahead writes countsForDay = tomorrow and can mark tomorrow as cleared")
    func reviewAhead() {
        let store = ReviewStoreStub(items: [F.card(.review, due: F.date(2024, 12, 18, 9))])
        #expect(store.todayQueue().isEmpty)
        let ahead = ReviewQueue.tomorrow(
            items: store.items, logs: [], limits: store.limits, calendar: F.calendar, now: F.now)
        let session = store.session(ahead)
        session.reveal()
        session.answer(.easy, at: 0)
        #expect(store.logs.first?.countsForDay == F.tomorrow)
        #expect(store.logs.first?.clearedQueue == true)
    }

    @Test("a word deleted during the session is skipped without writing")
    func deletedWord() {
        let store = ReviewStoreStub(items: words(3))
        let ids = store.items.map(\.id)
        let session = store.session(store.todayQueue())
        session.reveal()

        // Current card deleted: the answer skips it.
        store.items.removeFirst()
        #expect(session.answer(.good, at: 0) == .skipped)
        #expect(session.phase == .front)
        #expect(session.currentWordID == ids[1])
        #expect(session.total == 2)
        #expect(store.logs.isEmpty)

        // A later card deleted: dropped from the queue, the current one stays.
        store.items.removeLast()
        session.dropMissingWords(keeping: Set(store.items.map(\.id)))
        #expect(session.total == 1)
        #expect(session.currentWordID == ids[1])

        session.reveal()
        #expect(session.answer(.good, at: 0) == .saved)
        #expect(session.phase == .finished)
        #expect(session.summary?.reviewedCount == 1)
    }

    @Test("dropping the card on screen shows the next one; dropping everything finishes")
    func dropCurrent() {
        let store = ReviewStoreStub(items: words(3))
        let ids = store.items.map(\.id)
        let session = store.session(store.todayQueue())
        session.reveal()
        session.answer(.good, at: 0)
        session.reveal()
        session.dropMissingWords(keeping: [ids[0], ids[2]])
        #expect(session.position == 1)
        #expect(session.currentWordID == ids[2])
        #expect(session.phase == .front)
        session.dropMissingWords(keeping: [ids[0]])
        #expect(session.phase == .finished)
        #expect(session.summary?.reviewedCount == 1)
    }

    @Test("preview gives the scheduler's card for each rating on the back, without writing")
    func preview() {
        let store = ReviewStoreStub(items: words(1))
        let session = store.session(store.todayQueue())
        #expect(session.preview(.good) == nil)
        session.reveal()
        #expect(session.preview(.again)?.due == F.now.addingTimeInterval(60))
        #expect(session.preview(.easy)?.due == F.now.addingTimeInterval(4 * 86_400))
        #expect(store.logs.isEmpty)
    }

    /// A fuzz source that returns a different value on each call and counts the calls.
    final class CountingRandom: @unchecked Sendable {
        private let lock = NSLock()
        private var calls = 0
        var count: Int { lock.withLock { calls } }
        func next() -> Double {
            lock.withLock {
                calls += 1
                return [0.05, 0.95, 0.5, 0.25, 0.75][(calls - 1) % 5]
            }
        }
    }

    private func fuzzedSession(_ store: ReviewStoreStub, _ random: CountingRandom) -> ReviewSession {
        ReviewSession(
            queue: store.todayQueue(), studyLanguageID: F.language, calendar: F.calendar,
            scheduler: FSRSScheduler(random: { random.next() }), now: { [unowned store] in store.clock },
            snapshot: { [unowned store] in store.snapshot },
            persist: { [unowned store] in try store.persist($0, $1, $2) })
    }

    @Test("the fuzzed interval on the button is the one saved; reading the preview never draws again")
    func previewIsSaved() throws {
        // A review card with stability 20: "Bom" and "Fácil" land on fuzzed intervals.
        let item = ReviewItem(
            id: UUID(), createdAt: F.date(2024, 11, 1),
            card: ReviewCard(
                state: .review, step: nil, stability: 20, difficulty: 5, due: F.date(2024, 12, 17, 8),
                lastReview: F.date(2024, 11, 27)))
        for rating in [ReviewRating.good, .easy, .hard] {
            let store = ReviewStoreStub(items: [item])
            let random = CountingRandom()
            let session = fuzzedSession(store, random)
            session.reveal()
            let draws = random.count
            #expect(draws >= 1)
            let shown = try #require(session.preview(rating))
            for _ in 0..<5 { #expect(session.preview(rating) == shown) }
            #expect(random.count == draws)

            store.clock = F.now.addingTimeInterval(9)
            #expect(session.answer(rating, at: 0) == .saved)
            #expect(random.count == draws)
            let saved = try #require(store.items[0].card)
            // Same interval as the button, counted from the answer.
            #expect(saved.due == shown.due.addingTimeInterval(9))
            #expect(saved.lastReview == store.clock)
            #expect(saved.state == shown.state && saved.stability == shown.stability)
        }
    }

    @Test("a stored card changed after the reveal is scheduled again from the stored one")
    func changedAfterReveal() throws {
        let store = ReviewStoreStub(items: words(1))
        let session = store.session(store.todayQueue())
        session.reveal()
        let id = store.items[0].id
        let stored = ReviewCard(
            state: .review, step: nil, stability: 1, difficulty: 5, due: F.now, lastReview: F.date(2024, 12, 16))
        store.items[0] = ReviewItem(id: id, createdAt: store.items[0].createdAt, card: stored)
        #expect(session.answer(.again, at: 0) == .saved)
        #expect(store.items[0].card?.state == .relearning)
    }

    @Test("an answer after midnight is refused as expired and writes nothing (today and ahead)")
    func expiredAtMidnight() {
        let store = ReviewStoreStub(items: words(2))
        let session = store.session(store.todayQueue())
        session.reveal()
        #expect(session.startedOnDay == F.today)
        store.clock = F.date(2024, 12, 17, 23, 59)
        #expect(!session.isExpired)
        #expect(session.answer(.good, at: 0) == .saved)
        session.reveal()
        store.clock = F.date(2024, 12, 18, 0, 1)
        #expect(session.isExpired)
        #expect(session.answer(.good, at: 1) == .expired)
        #expect(store.logs.count == 1)
        #expect(session.phase == .back)

        let ahead = ReviewStoreStub(items: [F.card(.review, due: F.date(2024, 12, 18, 9))])
        let aheadSession = ahead.session(ReviewQueue.tomorrow(
            items: ahead.items, logs: [], limits: ahead.limits, calendar: F.calendar, now: F.now))
        #expect(aheadSession.countsForDay == F.tomorrow)
        aheadSession.reveal()
        ahead.clock = F.date(2024, 12, 18, 0, 1)
        #expect(aheadSession.isExpired)
        #expect(aheadSession.answer(.good, at: 0) == .expired)
        #expect(ahead.logs.isEmpty)
    }

    @Test("an empty queue finishes at once with an empty summary")
    func emptyQueue() {
        let store = ReviewStoreStub(items: [])
        let session = store.session(store.todayQueue())
        #expect(session.phase == .finished)
        #expect(session.summary?.reviewedCount == 0)
        #expect(session.summary?.accuracyPercent == nil)
        session.reveal()
        #expect(session.answer(.good, at: 0) == .ignored)
    }
}
