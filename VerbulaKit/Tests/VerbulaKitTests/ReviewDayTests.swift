import Foundation
import Testing
@testable import Study

@Suite("ReviewDay: the local midnight-to-midnight day (door 6, AD-121)")
struct ReviewDayTests {
    static let saoPaulo: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Sao_Paulo")!
        return calendar
    }()

    static func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0, calendar: Calendar = saoPaulo) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    static func card(due: Date) -> ReviewCard {
        ReviewCard(state: .review, step: nil, stability: 10, difficulty: 5, due: due, lastReview: nil)
    }

    @Test func startAndNextMidnightAreLocalMidnights() {
        let day = ReviewDay(now: Self.date(2026, 12, 17, 15, 30), calendar: Self.saoPaulo)
        #expect(day.start == Self.date(2026, 12, 17))
        #expect(day.nextMidnight == Self.date(2026, 12, 18))
    }

    @Test func dueTodayIsBeforeNextMidnightIncludingOverdue() {
        let day = ReviewDay(now: Self.date(2026, 12, 17, 9), calendar: Self.saoPaulo)
        #expect(day.isDueToday(Self.date(2026, 12, 17, 23, 59)))
        #expect(day.isDueToday(Self.date(2026, 12, 12)))  // overdue 5 days
        #expect(!day.isDueToday(Self.date(2026, 12, 18)))  // exactly next midnight is tomorrow
        #expect(day.isDueToday(nil as ReviewCard?))        // new word
        #expect(!day.isDueToday(Self.card(due: Self.date(2026, 12, 19))))
    }

    @Test func turnOfTheDayMovesTomorrowsCardsToToday() {
        // criterion 22: 23:59 with 5 due tomorrow → 00:00 they are due today.
        let due = Self.date(2026, 12, 18, 8)
        let before = ReviewDay(now: Self.date(2026, 12, 17, 23, 59), calendar: Self.saoPaulo)
        let after = ReviewDay(now: Self.date(2026, 12, 18, 0, 0), calendar: Self.saoPaulo)
        #expect(!before.isDueToday(due))
        #expect(after.isDueToday(due))
    }

    @Test func addingDaysAndTomorrow() {
        let day = ReviewDay(now: Self.date(2026, 12, 31, 20), calendar: Self.saoPaulo)
        #expect(day.tomorrow.start == Self.date(2027, 1, 1))
        #expect(day.tomorrow.nextMidnight == Self.date(2027, 1, 2))
        #expect(day.adding(days: 6).start == Self.date(2027, 1, 6))
        #expect(day.adding(days: -1).start == Self.date(2026, 12, 30))
        #expect(day.adding(days: 0) == day)
    }

    @Test func containsIsHalfOpen() {
        let day = ReviewDay(now: Self.date(2026, 12, 17, 10), calendar: Self.saoPaulo)
        #expect(day.contains(Self.date(2026, 12, 17)))
        #expect(day.contains(Self.date(2026, 12, 17, 23, 59)))
        #expect(!day.contains(Self.date(2026, 12, 18)))
        #expect(!day.contains(Self.date(2026, 12, 16, 23, 59)))
    }

    @Test func daylightSavingDayFollowsTheCalendar() {
        var newYork = Calendar(identifier: .gregorian)
        newYork.timeZone = TimeZone(identifier: "America/New_York")!
        // 2026-03-08: clocks jump from 2:00 to 3:00, the day is 23 hours long.
        let day = ReviewDay(now: Self.date(2026, 3, 8, 12, calendar: newYork), calendar: newYork)
        #expect(day.nextMidnight.timeIntervalSince(day.start) == 23 * 3600)
        #expect(day.nextMidnight == Self.date(2026, 3, 9, calendar: newYork))
    }
}
