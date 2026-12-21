import Foundation
import Testing
@testable import Study

@Suite("J5 statistics: saved words, review habit and accuracy per week (3a criteria 44, 49–57)")
struct StudyStatsTests {
    typealias F = QueueFixture

    private func stats(
        words: [Date] = [], logs: [ReviewLogRecord] = [], period: StudyStatsPeriod = .standard, now: Date = F.now
    ) -> StudyStats {
        StudyStats.make(wordCreatedAt: words, logs: logs, period: period, calendar: F.calendar, now: now)
    }

    @Test("periods are 4, 8 (default), 12 and 26 weeks, Monday-based, ending with the current week")
    func periods() {
        #expect(StudyStatsPeriod.allCases.map(\.weeks) == [4, 8, 12, 26])
        #expect(StudyStatsPeriod.standard == .eightWeeks)
        for period in StudyStatsPeriod.allCases {
            let weeks = stats(period: period).weeks
            #expect(weeks.count == period.weeks)
            #expect(weeks.last?.start == F.date(2024, 12, 16))  // Monday of Tuesday 17 Dec
            #expect(weeks.allSatisfy { F.calendar.component(.weekday, from: $0.start) == 2 })
        }
        #expect(stats(period: .fourWeeks).weeks.first?.start == F.date(2024, 11, 25))
    }

    @Test("on a Sunday or a Monday the current week still starts on that Monday")
    func weekEdges() {
        #expect(stats(now: F.date(2024, 12, 22, 23, 59)).currentWeek.start == F.date(2024, 12, 16))
        #expect(stats(now: F.date(2024, 12, 23, 0, 0)).currentWeek.start == F.date(2024, 12, 23))
    }

    @Test("saved words count createdAt per week; Sunday 23:59 belongs to the week ending that Sunday")
    func savedWords() {
        let words = [
            F.date(2024, 12, 15, 23, 59),  // Sunday → week of 9 Dec
            F.date(2024, 12, 16, 0, 0),    // Monday → current week
            F.date(2024, 12, 17, 9),
            F.date(2024, 12, 9),
            F.date(2024, 10, 1),           // before the period
        ]
        let result = stats(words: words)
        #expect(result.currentWeek.savedWords == 2)
        #expect(result.weeks[result.weeks.count - 2].savedWords == 2)
        #expect(result.weeks.map(\.savedWords).reduce(0, +) == 4)
    }

    @Test("days: completed by a cleared log of that countsForDay, otherwise not; after today upcoming")
    func days() {
        let logs = [
            F.log(stateBefore: .review, reviewedAt: F.date(2024, 12, 16, 20), countsForDay: F.date(2024, 12, 16),
                  clearedQueue: true),
            // Reviewing ahead on Monday for Tuesday marks Tuesday (today).
            F.log(stateBefore: .review, reviewedAt: F.date(2024, 12, 16, 21), countsForDay: F.date(2024, 12, 17),
                  clearedQueue: true),
            // Answers that did not clear the queue do not complete a day.
            F.log(stateBefore: .review, reviewedAt: F.date(2024, 12, 13, 8), countsForDay: F.date(2024, 12, 13)),
            F.log(stateBefore: .review, reviewedAt: F.date(2024, 12, 12, 8), countsForDay: F.date(2024, 12, 12),
                  clearedQueue: true),
        ]
        let result = stats(logs: logs)
        let current = result.currentWeek
        #expect(current.days.map(\.date) == (16...22).map { F.date(2024, 12, $0) })
        #expect(current.days.map(\.status) == [.completed, .completed] + Array(repeating: .upcoming, count: 5))
        #expect(current.completedDays == 2)
        #expect(current.elapsedDays == 2)

        let previous = result.weeks[result.weeks.count - 2]
        #expect(previous.completedDays == 1)
        #expect(previous.elapsedDays == 7)
        #expect(previous.days[3].status == .completed)     // Thursday 12
        #expect(previous.days[4].status == .notCompleted)  // Friday 13
    }

    @Test("today without a cleared queue is not completed, and it counts as elapsed")
    func todayPending() {
        let current = stats().currentWeek
        #expect(current.days[1].status == .notCompleted)
        #expect(current.elapsedDays == 2)
        #expect(current.completedDays == 0)
    }

    @Test("accuracy is non-Errei over all answers by reviewedAt, rounded; no answers is nil")
    func accuracy() {
        let ratings: [ReviewRating] = [.good, .hard, .easy, .again, .good, .good, .good, .hard]  // 7/8 = 87.5%
        let logs = ratings.map { F.log(rating: $0, stateBefore: .review, reviewedAt: F.date(2024, 12, 16, 9)) }
            + [F.log(rating: .again, stateBefore: .review, reviewedAt: F.date(2024, 12, 15, 23, 59),
                     countsForDay: F.date(2024, 12, 16))]
        let result = stats(logs: logs)
        #expect(result.currentWeek.answers == 8)
        #expect(result.currentWeek.correctAnswers == 7)
        #expect(result.currentWeek.accuracyPercent == 88)
        let previous = result.weeks[result.weeks.count - 2]
        #expect(previous.answers == 1)
        #expect(previous.accuracyPercent == 0)
        #expect(result.weeks[0].accuracyPercent == nil)
    }

    @Test("no words and no answers in the period is the empty state with zeros")
    func empty() {
        let old = stats(words: [F.date(2024, 1, 1)], logs: [F.log(stateBefore: .new, reviewedAt: F.date(2024, 1, 1),
                                                                    countsForDay: F.date(2024, 1, 1))])
        #expect(old.isEmpty)
        #expect(old.weeks.allSatisfy { $0.savedWords == 0 && $0.accuracyPercent == nil && $0.completedDays == 0 })
        #expect(!stats(words: [F.now]).isEmpty)
        #expect(!stats(logs: [F.log(stateBefore: .new)]).isEmpty)
    }

    @Test("\"Você revisou em d dos últimos 7 dias\" counts today and the 6 days before")
    func lastSevenDays() {
        let days = [17, 16, 14, 11, 10]  // 10 Dec is 7 days back: outside
        let logs = days.map {
            F.log(stateBefore: .review, reviewedAt: F.date(2024, 12, $0, 9), countsForDay: F.date(2024, 12, $0),
                  clearedQueue: true)
        } + [F.log(stateBefore: .review, countsForDay: F.date(2024, 12, 15))]
        #expect(StudyStats.completedDays(logs: logs, calendar: F.calendar, now: F.now) == 4)
    }

    @Test("targets: 15 words, 5 of 7 days, 85%")
    func targets() {
        #expect(StudyStats.savedWordsTarget == 15)
        #expect(StudyStats.completedDaysTarget == 5)
        #expect(StudyStats.accuracyTargetPercent == 85)
    }
}
