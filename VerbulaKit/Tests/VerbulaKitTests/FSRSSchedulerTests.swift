import Foundation
import Synchronization
import Testing
@testable import Study

/// SplitMix64, seeded: the injectable random source of the fuzz tests (criterion 9).
final class FSRSSeededRandom: Sendable {
    private let state: Mutex<UInt64>

    init(seed: UInt64) { state = Mutex(seed) }

    func next() -> Double {
        state.withLock { value in
            value &+= 0x9E37_79B9_7F4A_7C15
            var z = value
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            z ^= z >> 31
            return Double(z >> 11) / Double(UInt64(1) << 53)
        }
    }

    var source: FSRSScheduler.RandomSource { { self.next() } }
}

@Suite("FSRS scheduler rules (criteria 7, 8, 9, 12)")
struct FSRSSchedulerTests {
    static let t0 = FSRSVectors.t0
    static let day: TimeInterval = 86_400
    static let plain = FSRSScheduler(enableFuzzing: false)

    /// The card after "Bom, Bom, Bom" on each due date (spike values): its next "Bom" gives 46 days.
    static var reviewCard: ReviewCard {
        FSRSVectors.cases.first { $0.name == "review after good good good, on due" }!.card!
    }

    @Test("known spike values")
    func knownValues() {
        let again = Self.plain.next(nil, rating: .again, now: Self.t0)
        #expect(again.state == .learning)
        #expect(again.step == 0)
        #expect(again.due == Self.t0.addingTimeInterval(60))
        #expect(again.stability == 0.212)
        #expect(again.difficulty == 6.4133)

        let easy = Self.plain.next(nil, rating: .easy, now: Self.t0)
        #expect(easy.state == .review)
        #expect(easy.step == nil)
        #expect(easy.due == Self.t0.addingTimeInterval(8 * Self.day))
        #expect(easy.stability == 8.2956)
        #expect(easy.difficulty == 1.0)

        var card = Self.plain.next(nil, rating: .good, now: Self.t0)
        var now = Self.t0
        for _ in 0..<3 {
            now = card.due
            card = Self.plain.next(card, rating: .good, now: now)
        }
        #expect(card.state == .review)
        #expect(card.due.timeIntervalSince(now) == 46 * Self.day)
    }

    @Test("the result is never new, and a stored .new card is treated as a new card")
    func neverNew() {
        let stray = ReviewCard(state: .new, step: nil, stability: nil, difficulty: nil, due: Self.t0, lastReview: nil)
        for rating in ReviewRating.allCases {
            let fromNil = Self.plain.next(nil, rating: rating, now: Self.t0)
            #expect(fromNil.state != .new)
            #expect(Self.plain.next(stray, rating: rating, now: Self.t0) == fromNil)
        }
    }

    @Test("same-day and early answers use the time since the last answer, not the due date (criterion 8)")
    func elapsedTimeNotDueDate() {
        let card = Self.reviewCard
        let lastReview = card.lastReview!
        let sameDay = Self.plain.next(card, rating: .good, now: lastReview.addingTimeInterval(2 * 3600))
        let early = Self.plain.next(card, rating: .good, now: lastReview.addingTimeInterval(4 * Self.day))
        let onDue = Self.plain.next(card, rating: .good, now: card.due)
        #expect(sameDay.stability! < early.stability!)
        #expect(early.stability! < onDue.stability!)
        // 23 h 59 min is still the same-day formula; 24 h is the long-term one.
        let justUnder = Self.plain.next(card, rating: .good, now: lastReview.addingTimeInterval(Self.day - 60))
        let oneDay = Self.plain.next(card, rating: .good, now: lastReview.addingTimeInterval(Self.day))
        #expect(justUnder.stability == sameDay.stability)
        #expect(oneDay.stability! > sameDay.stability!)
    }

    @Test("retention is clamped to the A4 range 70%...97%")
    func retentionClamp() {
        #expect(FSRSScheduler().desiredRetention == 0.90)
        #expect(FSRSScheduler(desiredRetention: 0.5).desiredRetention == 0.70)
        #expect(FSRSScheduler(desiredRetention: 0.99).desiredRetention == 0.97)
        #expect(FSRSScheduler(desiredRetention: 0.85).desiredRetention == 0.85)
    }

    @Test("intervals are capped at 36500 days")
    func maximumInterval() {
        #expect(Self.plain.nextIntervalDays(1_000_000) == 36_500)
        #expect(Self.plain.nextIntervalDays(0.001) == 1)
    }

    /// py-fsrs `_get_fuzz_range` / `_get_fuzzed_interval` with `random()` patched to 0.0,
    /// 0.999999999 and 0.5: (interval, min, max, value at 0.5).
    static let fuzzVectors: [(Int, Int, Int, Int)] = [
        (1, 1, 1, 1), (2, 2, 2, 2), (3, 2, 4, 3), (4, 3, 5, 4), (5, 4, 6, 5), (7, 5, 9, 7),
        (8, 6, 10, 8), (10, 8, 12, 10), (11, 9, 13, 11), (19, 16, 22, 19), (20, 17, 23, 20),
        (21, 18, 24, 21), (46, 42, 50, 46), (100, 93, 107, 100), (365, 345, 385, 365),
        (1000, 948, 1052, 1000), (36499, 34672, 36500, 35586), (36500, 34673, 36500, 35587),
    ]

    @Test("fuzz range matches py-fsrs (criterion 9)")
    func fuzzRanges() {
        for (days, low, high, _) in Self.fuzzVectors {
            #expect(Self.plain.fuzzRange(intervalDays: days) == low...high, "\(days) days")
        }
    }

    @Test("fuzzed review intervals match py-fsrs for fixed draws")
    func fuzzedDraws() {
        // py-fsrs review_card on the "Bom, Bom, Bom" card at its due date, random() patched.
        let expected: [(Double, [ReviewRating: Int])] = [
            (0.0, [.hard: 28, .good: 42, .easy: 71]),
            (0.25, [.hard: 30, .good: 44, .easy: 74]),
            (0.5, [.hard: 32, .good: 46, .easy: 77]),
            (0.999999999, [.hard: 36, .good: 50, .easy: 83]),
        ]
        let card = Self.reviewCard
        for (draw, days) in expected {
            let scheduler = FSRSScheduler(random: { draw })
            for (rating, expectedDays) in days {
                let next = scheduler.next(card, rating: rating, now: card.due)
                #expect(next.due.timeIntervalSince(card.due) == Double(expectedDays) * Self.day, "\(draw) \(rating)")
            }
            // Relearning steps are never fuzzed.
            #expect(scheduler.next(card, rating: .again, now: card.due).due == card.due.addingTimeInterval(600))
        }
        // Draw 0 gives the low end, 0.5 the middle, 0.999999999 the high end, as in py-fsrs.
        for (days, low, high, mid) in Self.fuzzVectors {
            for (draw, expectedDays) in [(0.0, low), (0.5, mid), (0.999999999, high)] {
                let scheduler = FSRSScheduler(random: { draw })
                let fuzzed = scheduler.fuzzedInterval(Double(days) * Self.day)
                #expect(fuzzed == Double(expectedDays) * Self.day, "\(days) days, draw \(draw)")
            }
        }
    }

    @Test("with a seeded source, fuzzed review intervals stay inside the py-fsrs range (criterion 9)")
    func seededFuzzStaysInRange() {
        let random = FSRSSeededRandom(seed: 20_261_219)
        let fuzzed = FSRSScheduler(random: random.source)
        var seen = Set<Int>()
        let card = Self.reviewCard
        for _ in 0..<500 {
            let next = fuzzed.next(card, rating: .good, now: card.due)
            let days = Int(next.due.timeIntervalSince(card.due) / Self.day)
            #expect((42...50).contains(days))
            #expect(next.stability == Self.plain.next(card, rating: .good, now: card.due).stability)
            seen.insert(days)
        }
        #expect(seen == Set(42...50))

        // Same seed, same sequence.
        let a = FSRSScheduler(random: FSRSSeededRandom(seed: 7).source)
        let b = FSRSScheduler(random: FSRSSeededRandom(seed: 7).source)
        for _ in 0..<20 {
            #expect(a.next(card, rating: .easy, now: card.due) == b.next(card, rating: .easy, now: card.due))
        }
    }

    @Test("intervals under 2.5 days and learning steps are not fuzzed")
    func shortIntervalsNotFuzzed() {
        let fuzzed = FSRSScheduler(random: { 0.999 })
        for rating in ReviewRating.allCases where rating != .easy {
            #expect(fuzzed.next(nil, rating: rating, now: Self.t0) == Self.plain.next(nil, rating: rating, now: Self.t0))
        }
        // Learning step 1 + Bom graduates to 2 days: under 2.5, no fuzz.
        let step1 = Self.plain.next(nil, rating: .good, now: Self.t0)
        let graduated = fuzzed.next(step1, rating: .good, now: step1.due)
        #expect(graduated.due.timeIntervalSince(step1.due) == 2 * Self.day)
    }

    @Test("previews ignore fuzz and do not draw from the random source (criterion 12)")
    func previewsDeterministic() {
        let calls = Mutex(0)
        let fuzzed = FSRSScheduler(random: { calls.withLock { $0 += 1 }; return 0.0 })
        let card = Self.reviewCard
        let previews = fuzzed.previews(card, now: card.due)
        #expect(calls.withLock { $0 } == 0)
        #expect(previews[.good]!.due.timeIntervalSince(card.due) == 46 * Self.day)
        let newPreviews = fuzzed.previews(nil, now: Self.t0)
        #expect(newPreviews[.again]!.due.timeIntervalSince(Self.t0) == 60)
        #expect(newPreviews[.hard]!.due.timeIntervalSince(Self.t0) == 330)
        #expect(newPreviews[.good]!.due.timeIntervalSince(Self.t0) == 600)
        #expect(newPreviews[.easy]!.due.timeIntervalSince(Self.t0) == 8 * Self.day)
    }
}
