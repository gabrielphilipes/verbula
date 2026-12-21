import Foundation
import Testing
@testable import Study

@Suite("ReviewIntervalFormat: the interval text (criterion 12)")
struct ReviewIntervalFormatTests {
    static let minute: TimeInterval = 60
    static let hour: TimeInterval = 3600
    static let day: TimeInterval = 86_400

    static let examples: [(TimeInterval, String)] = [
        // criterion 12 examples
        (330.0, "6 min"),
        (2 * day, "2 dias"),
        (46 * day, "1,5 mês"),
        (400 * day, "1,1 ano"),
        // criterion 11 frame ("< 1 min · 1", "6 min · 2", "1 dia · 3", "4 dias · 4")
        (59.0, "< 1 min"),
        (1 * day, "1 dia"),
        (4 * day, "4 dias"),
        // FSRS spike intervals
        (60.0, "< 1 min"),
        (61.0, "1 min"),
        (600.0, "10 min"),
        (8 * day, "8 dias"),
        (32 * day, "1,1 mês"),
        (77 * day, "2,6 meses"),
    ]

    static let edgeCases: [(TimeInterval, String)] = [
        (0.0, "< 1 min"),
        (-30.0, "< 1 min"),
        (29.0, "< 1 min"),
        (30.0, "< 1 min"),
        (59.9, "< 1 min"),          // exact threshold, not rounded
        (89.0, "1 min"),
        (90.0, "2 min"),            // 1,5 min rounds up
        (59 * minute + 29, "59 min"),
        (59 * minute + 30, "1 h"),  // rounds up into hours
        (90 * minute, "2 h"),       // 1,5 h rounds up
        (23 * hour, "23 h"),
        (23 * hour + 30 * minute, "1 dia"),
        (1.4 * day, "1 dia"),
        (1.5 * day, "2 dias"),
        (29 * day, "29 dias"),
        (29.5 * day, "1 mês"),      // 30 days rounded → months, ",0" dropped
        (30 * day, "1 mês"),
        (60 * day, "2 meses"),
        (297 * day, "9,9 meses"),
        (299 * day, "10 meses"),    // 9,97 → 10,0 → whole number
        (364 * day, "12 meses"),
        (365 * day, "1 ano"),
        (730 * day, "2 anos"),
        (3650 * day, "10 anos"),
        (36_500 * day, "100 anos"),
    ]

    @Test(arguments: examples)
    func formats(_ interval: TimeInterval, _ expected: String) {
        #expect(ReviewIntervalFormat.string(for: interval) == expected)
    }

    @Test(arguments: edgeCases)
    func edges(_ interval: TimeInterval, _ expected: String) {
        #expect(ReviewIntervalFormat.string(for: interval) == expected)
    }

    @Test func nonFiniteReadsAsUnderAMinute() {
        #expect(ReviewIntervalFormat.string(for: .nan) == "< 1 min")
        #expect(ReviewIntervalFormat.string(for: .infinity) == "< 1 min")
    }

    @Test func fromNowToDate() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(ReviewIntervalFormat.string(from: now, to: now.addingTimeInterval(2 * Self.day)) == "2 dias")
    }
}
