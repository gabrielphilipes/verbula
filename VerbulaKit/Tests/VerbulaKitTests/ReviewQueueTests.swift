import Foundation
import Testing
@testable import Study

/// Shared values for the phase 3a queue, session and stats tests.
enum QueueFixture {
    static let language = UUID()

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Sao_Paulo")!
        calendar.locale = Locale(identifier: "pt_BR")
        return calendar
    }

    /// A local date and time in `calendar`.
    static func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    /// Tuesday 17 Dec 2024, 10:00 local.
    static let now = date(2024, 12, 17, 10)
    static let today = date(2024, 12, 17)
    static let tomorrow = date(2024, 12, 18)

    static func newWord(createdAt: Date = date(2024, 12, 1), id: UUID = UUID()) -> ReviewItem {
        ReviewItem(id: id, createdAt: createdAt, card: nil)
    }

    static func card(_ state: ReviewCardState, due: Date, id: UUID = UUID()) -> ReviewItem {
        ReviewItem(
            id: id, createdAt: date(2024, 11, 1),
            card: ReviewCard(
                state: state, step: state == .review ? nil : 0, stability: 1, difficulty: 5, due: due,
                lastReview: date(2024, 11, 2)
            )
        )
    }

    static func log(
        _ wordID: UUID = UUID(), rating: ReviewRating = .good, stateBefore: ReviewCardState,
        reviewedAt: Date = now, countsForDay: Date = today, clearedQueue: Bool = false
    ) -> ReviewLogRecord {
        ReviewLogRecord(
            wordID: wordID, studyLanguageID: language, rating: rating, stateBefore: stateBefore,
            reviewedAt: reviewedAt, countsForDay: countsForDay, clearedQueue: clearedQueue, durationSeconds: 3
        )
    }
}

@Suite("Review queue: order, limits and day counts (3a criteria 6, 17, 18–22, 38, 44, 45)")
struct ReviewQueueTests {
    typealias F = QueueFixture
    let limits = ReviewLimits.standard

    private func today(_ items: [ReviewItem], _ logs: [ReviewLogRecord] = [], limits: ReviewLimits? = nil) -> ReviewQueue {
        ReviewQueue.today(items: items, logs: logs, limits: limits ?? self.limits, calendar: F.calendar, now: F.now)
    }

    @Test("learning first by due, then reviews most overdue first, then new oldest first")
    func order() {
        let relearn = F.card(.relearning, due: F.date(2024, 12, 17, 9))
        let learn = F.card(.learning, due: F.date(2024, 12, 17, 8))
        let lateLearn = F.card(.learning, due: F.date(2024, 12, 17, 23, 59))
        let review = F.card(.review, due: F.date(2024, 12, 16))
        let overdue = F.card(.review, due: F.date(2024, 12, 12))
        let newer = F.newWord(createdAt: F.date(2024, 12, 10))
        let older = F.newWord(createdAt: F.date(2024, 12, 2))
        let queue = today([newer, review, relearn, older, lateLearn, overdue, learn])

        // AD-124: `lateLearn` is due later today, beyond the 20 min learn-ahead, so it waits.
        #expect(queue.wordIDs == [learn.id, relearn.id, overdue.id, review.id, older.id, newer.id])
        #expect(queue.learningCount == 2)
        #expect(queue.reviewCount == 2)
        #expect(queue.newCount == 2)
        #expect(queue.reviewsCount == 4)
        #expect(queue.day == F.today)
    }

    @Test("a card due tomorrow is not due today; overdue by 5 days is")
    func dueBoundary() {
        let atMidnight = F.card(.review, due: F.tomorrow)
        let justBefore = F.card(.review, due: F.tomorrow.addingTimeInterval(-1))
        let fiveDays = F.card(.review, due: F.date(2024, 12, 12, 10))
        let queue = today([atMidnight, justBefore, fiveDays])
        #expect(queue.wordIDs == [fiveDays.id, justBefore.id])
    }

    @Test("AD-124: a learning card joins today's queue only within 20 minutes of its due time")
    func learnAhead() {
        let inTen = F.card(.learning, due: F.now.addingTimeInterval(10 * 60))
        let inTwenty = F.card(.relearning, due: F.now.addingTimeInterval(20 * 60))
        let inThirty = F.card(.learning, due: F.now.addingTimeInterval(30 * 60))
        let queue = today([inThirty, inTwenty, inTen])
        #expect(queue.wordIDs == [inTen.id, inTwenty.id])
        // Later today the waiting card is due, and a day that is not today keeps every learning card.
        let later = ReviewQueue.today(
            items: [inThirty], logs: [], limits: limits, calendar: F.calendar, now: F.now.addingTimeInterval(15 * 60))
        #expect(later.wordIDs == [inThirty.id])
        let fullDay = ReviewQueue.forDay(F.today, items: [inThirty], logs: [], limits: limits, calendar: F.calendar)
        #expect(fullDay.wordIDs == [inThirty.id])
    }

    @Test("new limit 20 with 3 started today and 40 new words gives 17 new")
    func newLimit() {
        let started = (0..<3).map { _ in F.card(.learning, due: F.date(2024, 12, 20)) }
        let logs = started.map { F.log($0.id, stateBefore: .new) }
        let new = (0..<40).map { F.newWord(createdAt: F.date(2024, 12, 1).addingTimeInterval(Double($0))) }
        let queue = today(started + new, logs)
        #expect(queue.newCount == 17)
        #expect(queue.wordIDs == new.prefix(17).map(\.id))
    }

    @Test("a word counts as started on the day of its first log only")
    func newStartedUsesFirstLog() {
        let word = F.card(.review, due: F.date(2024, 12, 30))
        let logs = [
            F.log(word.id, stateBefore: .review, reviewedAt: F.now, countsForDay: F.today),
            F.log(word.id, stateBefore: .new, reviewedAt: F.date(2024, 12, 10), countsForDay: F.date(2024, 12, 10)),
        ]
        let new = (0..<25).map { _ in F.newWord() }
        #expect(today([word] + new, logs).newCount == 20)
    }

    @Test("review limit 200 with 198 answered today and 10 due gives 2")
    func reviewLimit() {
        let answered = (0..<198).map { _ in F.log(stateBefore: .review) }
        let due = (0..<10).map { F.card(.review, due: F.date(2024, 12, 10).addingTimeInterval(Double($0))) }
        let learning = F.card(.learning, due: F.now)
        let queue = today(due + [learning], answered)
        #expect(queue.reviewCount == 2)
        #expect(queue.learningCount == 1)
        #expect(queue.wordIDs == [learning.id] + due.prefix(2).map(\.id))
    }

    @Test("learning and relearning answers do not use the review limit; other days do not count")
    func limitsOnlyCountReviewsOfTheDay() {
        let logs = (0..<5).map { _ in F.log(stateBefore: .learning) }
            + (0..<5).map { _ in F.log(stateBefore: .relearning) }
            + (0..<5).map { _ in F.log(stateBefore: .review, countsForDay: F.tomorrow) }
            + (0..<5).map { _ in F.log(stateBefore: .review, countsForDay: F.date(2024, 12, 16)) }
        let due = (0..<10).map { _ in F.card(.review, due: F.date(2024, 12, 10)) }
        #expect(today(due, logs, limits: ReviewLimits(newCardsPerDay: 0, reviewsPerDay: 10)).reviewCount == 10)
    }

    @Test("learning cards stay even when both limits are used up; 0 new means no new words")
    func learningIgnoresLimits() {
        let learning = (0..<3).map { F.card(.learning, due: F.now.addingTimeInterval(Double($0))) }
        let review = F.card(.review, due: F.now)
        let queue = today(learning + [review, F.newWord()], limits: ReviewLimits(newCardsPerDay: 0, reviewsPerDay: 0))
        #expect(queue.wordIDs == learning.map(\.id))
    }

    @Test("estimated minutes: cards × 25 s rounded up, at least 1, 0 when empty")
    func minutes() {
        func minutes(_ n: Int) -> Int {
            ReviewQueue(day: F.today, wordIDs: (0..<n).map { _ in UUID() }, learningCount: 0, reviewCount: n, newCount: 0)
                .estimatedMinutes
        }
        #expect(minutes(0) == 0)
        #expect(minutes(1) == 1)
        #expect(minutes(12) == 5)
        #expect(minutes(13) == 6)
    }

    @Test("dueTodayCount equals today's queue count")
    func dueTodayCount() {
        let items = [F.card(.review, due: F.now), F.newWord(), F.card(.review, due: F.tomorrow)]
        let count = ReviewQueue.dueTodayCount(items: items, logs: [], limits: limits, calendar: F.calendar, now: F.now)
        #expect(count == 2)
    }

    @Test("the day turns at local midnight: 23:59 shows 0, 00:00 shows the 5 due the next day")
    func midnight() {
        let items = (0..<5).map { _ in F.card(.review, due: F.date(2024, 12, 18, 9)) }
        let before = ReviewQueue.dueTodayCount(
            items: items, logs: [], limits: limits, calendar: F.calendar, now: F.date(2024, 12, 17, 23, 59))
        let after = ReviewQueue.dueTodayCount(
            items: items, logs: [], limits: limits, calendar: F.calendar, now: F.date(2024, 12, 18, 0, 0))
        #expect(before == 0)
        #expect(after == 5)
    }

    @Test("tomorrow's queue includes tomorrow's due cards and new words, with tomorrow's limits")
    func tomorrowQueue() {
        let dueTomorrow = F.card(.review, due: F.date(2024, 12, 18, 15))
        let dueLater = F.card(.review, due: F.date(2024, 12, 19, 1))
        let new = (0..<25).map { F.newWord(createdAt: F.date(2024, 12, 1).addingTimeInterval(Double($0))) }
        // 5 new words already started ahead for tomorrow (AD-118): tomorrow takes up to 15 more.
        let ahead = (0..<5).map { _ in F.card(.learning, due: F.date(2024, 12, 25)) }
        let aheadLogs = ahead.map { F.log($0.id, stateBefore: .new, countsForDay: F.tomorrow) }
        let queue = ReviewQueue.tomorrow(
            items: [dueTomorrow, dueLater] + new + ahead, logs: aheadLogs, limits: limits, calendar: F.calendar,
            now: F.now)
        #expect(queue.day == F.tomorrow)
        #expect(queue.wordIDs == [dueTomorrow.id] + new.prefix(15).map(\.id))
        // Ahead answers do not touch today's new limit.
        let todayQueue = today(new + ahead, aheadLogs)
        #expect(todayQueue.newCount == 20)
    }

    @Test("daily counts cover today and the next 6 days from the cards as they are now")
    func dailyCounts() {
        let items = [
            F.card(.review, due: F.date(2024, 12, 16)),
            F.card(.review, due: F.date(2024, 12, 19, 12)),
            F.card(.review, due: F.date(2024, 12, 22, 12)),
        ]
        let counts = ReviewQueue.dailyCounts(items: items, logs: [], limits: limits, calendar: F.calendar, now: F.now)
        #expect(counts.map(\.day) == (17...23).map { F.date(2024, 12, $0) })
        #expect(counts.map(\.count) == [1, 1, 2, 2, 2, 3, 3])
    }

    @Test("day boundaries follow the calendar across a DST change")
    func daylightSaving() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        // 2024-03-10 has 23 hours in New York.
        let now = calendar.date(from: DateComponents(year: 2024, month: 3, day: 10, hour: 12))!
        let nextMidnight = calendar.date(from: DateComponents(year: 2024, month: 3, day: 11))!
        let items = [
            F.card(.review, due: nextMidnight.addingTimeInterval(-1)),
            F.card(.review, due: nextMidnight),
        ]
        let queue = ReviewQueue.today(items: items, logs: [], limits: limits, calendar: calendar, now: now)
        #expect(queue.wordIDs == [items[0].id])
        let tomorrow = ReviewQueue.tomorrow(items: items, logs: [], limits: limits, calendar: calendar, now: now)
        #expect(tomorrow.day == nextMidnight)
    }
}
