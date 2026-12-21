import Foundation
import Testing
@testable import Study

@Suite("ReviewFront: the front rotates the contexts (criterion 10, AD-122)")
struct ReviewFrontTests {
    static let base = Date(timeIntervalSince1970: 1_800_000_000)
    static let day: TimeInterval = 86_400

    static func at(_ days: Double) -> Date { base.addingTimeInterval(days * day) }

    /// Contexts saved on days 0, 1, 2 → newest first: c2 (1), c1 (2), c0 (3).
    let c0 = ReviewFront.Context(id: UUID(), savedAt: at(0))
    let c1 = ReviewFront.Context(id: UUID(), savedAt: at(1))
    let c2 = ReviewFront.Context(id: UUID(), savedAt: at(2))

    /// What the front shows at each of `count` reviews, the k-th answered on day `start + k`.
    func sequence(_ contexts: [ReviewFront.Context], reviews count: Int, from start: Double = 10) -> [UUID?] {
        (0..<count).map { k in
            let past = (0..<k).map { Self.at(start + Double($0)) }
            return ReviewFront.context(contexts: contexts, reviewDates: past)
        }
    }

    @Test func noContextShowsNothing() {
        #expect(ReviewFront.context(contexts: [], reviewDates: []) == nil)
        #expect(ReviewFront.context(contexts: [], reviewDates: [Self.at(1)]) == nil)
    }

    @Test func firstReviewShowsTheNewest() {
        #expect(ReviewFront.context(contexts: [c0, c1, c2], reviewDates: []) == c2.id)
        // input order does not matter
        #expect(ReviewFront.context(contexts: [c2, c0, c1], reviewDates: []) == c2.id)
    }

    @Test func threeContextsRotateAndWrap() {
        // criterion 10: reviews 1, 2, 3, 4 → contexts 1, 2, 3, 1
        #expect(sequence([c0, c1, c2], reviews: 7) == [c2.id, c1.id, c0.id, c2.id, c1.id, c0.id, c2.id])
    }

    @Test func oneContextAlwaysShowsIt() {
        #expect(sequence([c0], reviews: 3) == [c0.id, c0.id, c0.id])
    }

    @Test func reviewDatesInAnyOrder() {
        let dates = [Self.at(11), Self.at(10)]
        #expect(ReviewFront.context(contexts: [c0, c1, c2], reviewDates: dates) == c0.id)
    }

    @Test func aContextSavedMidLapJoinsOnTheNextLap() {
        // Lap 1 = c2, c1, c0. After two reviews (days 10, 11) c3 is saved on day 11.5.
        let c3 = ReviewFront.Context(id: UUID(), savedAt: Self.at(11.5))
        let all = [c0, c1, c2, c3]
        let reviews = (0..<9).map { Self.at(10 + Double($0)) }
        // The k-th front is chosen just before its answer; c3 exists from review 3 on.
        let shown = (0..<9).map { k in
            ReviewFront.context(contexts: k < 2 ? [c0, c1, c2] : all, reviewDates: Array(reviews.prefix(k)))
        }
        // review 3 still finishes lap 1 with c0; lap 2 (answered from day 13) starts with c3.
        #expect(shown == [c2.id, c1.id, c0.id, c3.id, c2.id, c1.id, c0.id, c3.id, c2.id])
    }

    @Test func aContextSavedRightAfterALapStartsTheNextLap() {
        // Three reviews finish lap 1; c3 is saved; review 4 starts lap 2 with every context.
        let c3 = ReviewFront.Context(id: UUID(), savedAt: Self.at(12.5))
        let past = [Self.at(10), Self.at(11), Self.at(12)]
        #expect(ReviewFront.context(contexts: [c0, c1, c2, c3], reviewDates: past) == c3.id)
    }

    @Test func aDeletedContextIsNeverShown() {
        // Lap 1 showed c2, c1; c0 is deleted before the third review → new lap from c2.
        let past = [Self.at(10), Self.at(11)]
        let shown = ReviewFront.context(contexts: [c1, c2], reviewDates: past)
        #expect(shown == c2.id)
    }

    @Test func reviewsOlderThanEveryContextStillRotate() {
        // A clock change put the reviews before the contexts' saved dates.
        let past = [Self.at(-5)]
        #expect(ReviewFront.context(contexts: [c0, c1, c2], reviewDates: past) == c1.id)
    }

    @Test func tiesOnSavedAtAreStable() {
        let a = ReviewFront.Context(id: UUID(uuidString: "00000000-0000-0000-0000-00000000000A")!, savedAt: Self.at(0))
        let b = ReviewFront.Context(id: UUID(uuidString: "00000000-0000-0000-0000-00000000000B")!, savedAt: Self.at(0))
        #expect(ReviewFront.context(contexts: [b, a], reviewDates: []) == a.id)
        #expect(ReviewFront.context(contexts: [a, b], reviewDates: [Self.at(1)]) == b.id)
    }
}
