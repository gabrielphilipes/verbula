import Foundation
import Testing
@testable import Study

@Suite("ReviewStatus: the J2 status (criteria 22-26)")
struct ReviewStatusTests {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Sao_Paulo")!
        return calendar
    }()

    static func date(_ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: d, hour: h, minute: min))!
    }

    static func day(_ d: Int, _ h: Int = 0, _ min: Int = 0) -> ReviewDay {
        ReviewDay(now: date(d, h, min), calendar: calendar)
    }

    static func card(_ state: ReviewCardState, due: Date) -> ReviewCard {
        ReviewCard(state: state, step: state == .review ? nil : 0, stability: 3, difficulty: 5, due: due, lastReview: nil)
    }

    @Test func noCardIsNew() {
        #expect(ReviewStatus.of(nil, day: Self.day(17, 10)) == .new)
        #expect(ReviewStatus.of(Self.card(.new, due: Self.date(30)), day: Self.day(17, 10)) == .new)
    }

    @Test func dueBeforeNextMidnightIsDueTodayInEveryState() {
        let day = Self.day(17, 10)
        for state in [ReviewCardState.learning, .review, .relearning] {
            #expect(ReviewStatus.of(Self.card(state, due: Self.date(17, 23, 59)), day: day) == .dueToday)
            #expect(ReviewStatus.of(Self.card(state, due: Self.date(12)), day: day) == .dueToday)  // overdue
        }
    }

    @Test func notDueTodayFollowsTheState() {
        let day = Self.day(17, 10)
        let tomorrow = Self.date(18)
        #expect(ReviewStatus.of(Self.card(.learning, due: tomorrow), day: day) == .learning)
        #expect(ReviewStatus.of(Self.card(.relearning, due: tomorrow), day: day) == .learning)
        #expect(ReviewStatus.of(Self.card(.review, due: tomorrow), day: day) == .upToDate)
    }

    @Test func midnightTurnsUpToDateIntoDueTodayWithoutAWrite() {
        // criterion 22: 23:59 "Em dia" → 00:00 "Vence hoje"
        let card = Self.card(.review, due: Self.date(18, 8))
        #expect(ReviewStatus.of(card, day: Self.day(17, 23, 59)) == .upToDate)
        #expect(ReviewStatus.of(card, day: Self.day(18, 0, 0)) == .dueToday)
    }

    @Test func labelsAndFilterOrder() {
        #expect(ReviewStatus.allCases.map(\.label) == ["Nova", "Vence hoje", "Aprendendo", "Em dia"])
    }

    @Test func detailShowsNextReviewOnlyForLearningAndUpToDate() {
        let day = Self.day(17, 10)
        // j2-b: "Aprendendo · próxima em 2 dias"
        #expect(ReviewStatus.detail(Self.card(.learning, due: Self.date(19, 10)), day: day) == "Aprendendo · próxima em 2 dias")
        #expect(ReviewStatus.detail(Self.card(.review, due: Self.date(17 + 4, 10)), day: day) == "Em dia · próxima em 4 dias")
        #expect(ReviewStatus.detail(nil, day: day) == "Nova")
        #expect(ReviewStatus.detail(Self.card(.review, due: Self.date(17, 9)), day: day) == "Vence hoje")
        #expect(ReviewStatus.nextReview(nil, day: day) == nil)
        #expect(ReviewStatus.nextReview(Self.card(.learning, due: Self.date(17, 22)), day: day) == nil)
        // Not due today but less than a day away: the interval of criterion 12.
        #expect(ReviewStatus.nextReview(Self.card(.learning, due: Self.date(18, 1)), day: Self.day(17, 23)) == "próxima em 2 h")
    }
}
