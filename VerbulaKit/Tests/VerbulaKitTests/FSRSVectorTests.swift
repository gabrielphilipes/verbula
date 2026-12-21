import Foundation
import Testing
@testable import Study

// Vectors generated with py-fsrs 6.3.4 (`Scheduler(enable_fuzzing=False)`, default parameters,
// learning steps 1 min / 10 min, relearning 10 min, maximum 36500 days). `t0` is
// 2026-12-19 12:00 UTC; `answeredAt` and `dueIn` are seconds (from `t0` and from the answer).

struct FSRSExpected: Sendable {
    let state: ReviewCardState
    let step: Int?
    let dueIn: TimeInterval
    let stability: Double
    let difficulty: Double

    init(state: ReviewCardState, step: Int?, dueIn: TimeInterval, stability: Double, difficulty: Double) {
        self.state = state
        self.step = step
        self.dueIn = dueIn
        self.stability = stability
        self.difficulty = difficulty
    }
}

struct FSRSVectorCase: Sendable, CustomTestStringConvertible {
    let name: String
    let card: ReviewCard?
    let answeredAt: TimeInterval
    let retention: Double
    let expected: [ReviewRating: FSRSExpected]

    var testDescription: String { name }
}

enum FSRSVectors {
    static let t0 = Date(timeIntervalSince1970: 1_797_681_600)  // 2026-12-19T12:00:00Z

    typealias Case = FSRSVectorCase

    static let cases: [FSRSVectorCase] = [
        // new
        Case(name: "new", card: nil, answeredAt: 0, retention: 0.9,
             expected: [
                .again: .init(state: .learning, step: 0, dueIn: 60, stability: 0.2120, difficulty: 6.4133),
                .hard: .init(state: .learning, step: 0, dueIn: 330, stability: 1.2931, difficulty: 5.1122),
                .good: .init(state: .learning, step: 1, dueIn: 600, stability: 2.3065, difficulty: 2.1181),
                .easy: .init(state: .review, step: nil, dueIn: 691200, stability: 8.2956, difficulty: 1.0000),
             ]),
        // learning step 0
        Case(name: "learning step 0", card: ReviewCard(state: .learning, step: 0, stability: 0.212, difficulty: 6.4133, due: t0.addingTimeInterval(60), lastReview: t0.addingTimeInterval(0)), answeredAt: 60, retention: 0.9,
             expected: [
                .again: .init(state: .learning, step: 0, dueIn: 60, stability: 0.0834, difficulty: 8.8063),
                .hard: .init(state: .learning, step: 0, dueIn: 330, stability: 0.2120, difficulty: 7.6042),
                .good: .init(state: .learning, step: 1, dueIn: 600, stability: 0.2467, difficulty: 6.4021),
                .easy: .init(state: .review, step: nil, dueIn: 86400, stability: 0.4244, difficulty: 5.2000),
             ]),
        // learning step 1
        Case(name: "learning step 1", card: ReviewCard(state: .learning, step: 1, stability: 2.3065, difficulty: 2.118103970459016, due: t0.addingTimeInterval(600), lastReview: t0.addingTimeInterval(0)), answeredAt: 600, retention: 0.9,
             expected: [
                .again: .init(state: .learning, step: 0, dueIn: 60, stability: 0.7751, difficulty: 7.3945),
                .hard: .init(state: .learning, step: 1, dueIn: 600, stability: 2.3065, difficulty: 4.7529),
                .good: .init(state: .review, step: nil, dueIn: 172800, stability: 2.3065, difficulty: 2.1112),
                .easy: .init(state: .review, step: nil, dueIn: 345600, stability: 3.9461, difficulty: 1.0000),
             ]),
        // learning step 1 answered 3 days later
        Case(name: "learning step 1 answered 3 days later", card: ReviewCard(state: .learning, step: 1, stability: 2.3065, difficulty: 2.118103970459016, due: t0.addingTimeInterval(600), lastReview: t0.addingTimeInterval(0)), answeredAt: 277200, retention: 0.9,
             expected: [
                .again: .init(state: .learning, step: 0, dueIn: 60, stability: 0.6369, difficulty: 7.3945),
                .hard: .init(state: .learning, step: 1, dueIn: 600, stability: 9.2349, difficulty: 4.7529),
                .good: .init(state: .review, step: nil, dueIn: 1209600, stability: 13.8269, difficulty: 2.1112),
                .easy: .init(state: .review, step: nil, dueIn: 2073600, stability: 23.8831, difficulty: 1.0000),
             ]),
        // review on due
        Case(name: "review on due", card: ReviewCard(state: .review, step: nil, stability: 2.3065, difficulty: 2.111214235785395, due: t0.addingTimeInterval(173400), lastReview: t0.addingTimeInterval(600)), answeredAt: 173400, retention: 0.9,
             expected: [
                .again: .init(state: .relearning, step: 0, dueIn: 600, stability: 0.6077, difficulty: 7.3922),
                .hard: .init(state: .review, step: nil, dueIn: 691200, stability: 7.5174, difficulty: 4.7483),
                .good: .init(state: .review, step: nil, dueIn: 950400, stability: 10.9710, difficulty: 2.1043),
                .easy: .init(state: .review, step: nil, dueIn: 1641600, stability: 18.5343, difficulty: 1.0000),
             ]),
        // review after good good good, on due
        Case(name: "review after good good good, on due", card: ReviewCard(state: .review, step: nil, stability: 10.971048263078135, difficulty: 2.1043313908464483, due: t0.addingTimeInterval(1123800), lastReview: t0.addingTimeInterval(173400)), answeredAt: 1123800, retention: 0.9,
             expected: [
                .again: .init(state: .relearning, step: 0, dueIn: 600, stability: 1.5390, difficulty: 7.3900),
                .hard: .init(state: .review, step: nil, dueIn: 2764800, stability: 32.2280, difficulty: 4.7437),
                .good: .init(state: .review, step: nil, dueIn: 3974400, stability: 46.3169, difficulty: 2.0975),
                .easy: .init(state: .review, step: nil, dueIn: 6652800, stability: 77.1702, difficulty: 1.0000),
             ]),
        // review answered early (before due)
        Case(name: "review answered early (before due)", card: ReviewCard(state: .review, step: nil, stability: 10.971048263078135, difficulty: 2.1043313908464483, due: t0.addingTimeInterval(1123800), lastReview: t0.addingTimeInterval(173400)), answeredAt: 529800, retention: 0.9,
             expected: [
                .again: .init(state: .relearning, step: 0, dueIn: 600, stability: 1.4076, difficulty: 7.3900),
                .hard: .init(state: .review, step: nil, dueIn: 1814400, stability: 20.5276, difficulty: 4.7437),
                .good: .init(state: .review, step: nil, dueIn: 2332800, stability: 26.8615, difficulty: 2.0975),
                .easy: .init(state: .review, step: nil, dueIn: 3542400, stability: 40.7323, difficulty: 1.0000),
             ]),
        // review answered same day
        Case(name: "review answered same day", card: ReviewCard(state: .review, step: nil, stability: 10.971048263078135, difficulty: 2.1043313908464483, due: t0.addingTimeInterval(1123800), lastReview: t0.addingTimeInterval(173400)), answeredAt: 180600, retention: 0.9,
             expected: [
                .again: .init(state: .relearning, step: 0, dueIn: 600, stability: 3.3272, difficulty: 7.3900),
                .hard: .init(state: .review, step: nil, dueIn: 950400, stability: 10.9710, difficulty: 4.7437),
                .good: .init(state: .review, step: nil, dueIn: 950400, stability: 10.9710, difficulty: 2.0975),
                .easy: .init(state: .review, step: nil, dueIn: 1468800, stability: 16.9392, difficulty: 1.0000),
             ]),
        // review answered late
        Case(name: "review answered late", card: ReviewCard(state: .review, step: nil, stability: 10.971048263078135, difficulty: 2.1043313908464483, due: t0.addingTimeInterval(1123800), lastReview: t0.addingTimeInterval(173400)), answeredAt: 3715800, retention: 0.9,
             expected: [
                .again: .init(state: .relearning, step: 0, dueIn: 600, stability: 1.8485, difficulty: 7.3900),
                .hard: .init(state: .review, step: nil, dueIn: 5011200, stability: 57.8889, difficulty: 4.7437),
                .good: .init(state: .review, step: nil, dueIn: 7689600, stability: 88.9854, difficulty: 2.0975),
                .easy: .init(state: .review, step: nil, dueIn: 13564800, stability: 157.0842, difficulty: 1.0000),
             ]),
        // relearning step 0
        Case(name: "relearning step 0", card: ReviewCard(state: .relearning, step: 0, stability: 1.53901253028147, difficulty: 7.389975788014609, due: t0.addingTimeInterval(1124400), lastReview: t0.addingTimeInterval(1123800)), answeredAt: 1124400, retention: 0.9,
             expected: [
                .again: .init(state: .relearning, step: 0, dueIn: 600, stability: 0.5311, difficulty: 9.1273),
                .hard: .init(state: .relearning, step: 0, dueIn: 900, stability: 1.5390, difficulty: 8.2526),
                .good: .init(state: .review, step: nil, dueIn: 172800, stability: 1.5718, difficulty: 7.3778),
                .easy: .init(state: .review, step: nil, dueIn: 259200, stability: 2.7040, difficulty: 6.5031),
             ]),
        // relearning answered 2 days later
        Case(name: "relearning answered 2 days later", card: ReviewCard(state: .relearning, step: 0, stability: 1.53901253028147, difficulty: 7.389975788014609, due: t0.addingTimeInterval(1124400), lastReview: t0.addingTimeInterval(1123800)), answeredAt: 1296600, retention: 0.9,
             expected: [
                .again: .init(state: .relearning, step: 0, dueIn: 600, stability: 0.4431, difficulty: 9.1273),
                .hard: .init(state: .relearning, step: 0, dueIn: 900, stability: 3.5478, difficulty: 8.2526),
                .good: .init(state: .review, step: nil, dueIn: 432000, stability: 4.8793, difficulty: 7.3778),
                .easy: .init(state: .review, step: nil, dueIn: 691200, stability: 7.7950, difficulty: 6.5031),
             ]),
        // review on due, retention 0.70
        Case(name: "review on due, retention 0.70", card: ReviewCard(state: .review, step: nil, stability: 10.971048263078135, difficulty: 2.1043313908464483, due: t0.addingTimeInterval(1123800), lastReview: t0.addingTimeInterval(173400)), answeredAt: 1123800, retention: 0.7,
             expected: [
                .again: .init(state: .relearning, step: 0, dueIn: 600, stability: 1.5390, difficulty: 7.3900),
                .hard: .init(state: .review, step: nil, dueIn: 25833600, stability: 32.2280, difficulty: 4.7437),
                .good: .init(state: .review, step: nil, dueIn: 37152000, stability: 46.3169, difficulty: 2.0975),
                .easy: .init(state: .review, step: nil, dueIn: 61948800, stability: 77.1702, difficulty: 1.0000),
             ]),
        // review on due, retention 0.97
        Case(name: "review on due, retention 0.97", card: ReviewCard(state: .review, step: nil, stability: 10.971048263078135, difficulty: 2.1043313908464483, due: t0.addingTimeInterval(1123800), lastReview: t0.addingTimeInterval(173400)), answeredAt: 1123800, retention: 0.97,
             expected: [
                .again: .init(state: .relearning, step: 0, dueIn: 600, stability: 1.5390, difficulty: 7.3900),
                .hard: .init(state: .review, step: nil, dueIn: 604800, stability: 32.2280, difficulty: 4.7437),
                .good: .init(state: .review, step: nil, dueIn: 864000, stability: 46.3169, difficulty: 2.0975),
                .easy: .init(state: .review, step: nil, dueIn: 1468800, stability: 77.1702, difficulty: 1.0000),
             ]),
    ]
}

@Suite("FSRS scheduler matches py-fsrs 6.3.4 (criteria 7, 8)")
struct FSRSVectorTests {
    static func rounded4(_ value: Double?) -> Double? {
        value.map { ($0 * 10_000).rounded() / 10_000 }
    }

    @Test("four answers from each state", arguments: FSRSVectors.cases)
    func vector(_ vector: FSRSVectorCase) {
        let scheduler = FSRSScheduler(desiredRetention: vector.retention, enableFuzzing: false)
        let now = FSRSVectors.t0.addingTimeInterval(vector.answeredAt)
        for rating in ReviewRating.allCases {
            let expected = vector.expected[rating]!
            let card = scheduler.next(vector.card, rating: rating, now: now)
            #expect(card.state == expected.state, "\(vector.name) \(rating)")
            #expect(card.step == expected.step, "\(vector.name) \(rating)")
            #expect(card.due.timeIntervalSince(now) == expected.dueIn, "\(vector.name) \(rating)")
            #expect(Self.rounded4(card.stability) == expected.stability, "\(vector.name) \(rating)")
            #expect(Self.rounded4(card.difficulty) == expected.difficulty, "\(vector.name) \(rating)")
            #expect(card.lastReview == now, "\(vector.name) \(rating)")
        }
    }

    @Test("previews give the non-fuzzed answer for every rating", arguments: FSRSVectors.cases)
    func previewsMatchVectors(_ vector: FSRSVectorCase) {
        let scheduler = FSRSScheduler(desiredRetention: vector.retention)  // fuzz on: previews ignore it
        let now = FSRSVectors.t0.addingTimeInterval(vector.answeredAt)
        let previews = scheduler.previews(vector.card, now: now)
        #expect(Set(previews.keys) == Set(ReviewRating.allCases))
        for (rating, card) in previews {
            let expected = vector.expected[rating]!
            #expect(card.state == expected.state)
            #expect(card.due.timeIntervalSince(now) == expected.dueIn, "\(vector.name) \(rating)")
            #expect(Self.rounded4(card.stability) == expected.stability)
        }
    }
}
