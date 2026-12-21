#if DEBUG
import Foundation

/// Phase 3a S8 (criterion 58): review states and answers for the Dev build's sample vocabulary, so
/// J1 opens with reviews and new words for today, J2 shows the four statuses ("figure out" is
/// "Aprendendo · próxima em 2 dias") and J5 has 8 weeks of answers. Everything goes through
/// `Vocabulary.answer`; a language that already has any answer is left untouched, so running it
/// twice changes nothing.
public enum SampleReviews {
    /// How each sample word starts, relative to `now`. `nil` = stays "Nova".
    enum Plan {
        case new
        case learning(dueIn: TimeInterval)
        case relearning(dueIn: TimeInterval)
        case review(dueIn: TimeInterval)
    }

    static let day: TimeInterval = 86_400

    static let plans: [String: Plan] = [
        "figure out": .learning(dueIn: 2 * day),
        "deploy": .review(dueIn: -1 * day),
        "thorough": .new,
        "eventually": .review(dueIn: -3 * day),
        "outage": .relearning(dueIn: -120),
        "rely on": .review(dueIn: -3_600),
        "bottleneck": .review(dueIn: 12 * day),
        "on the same page": .review(dueIn: -2 * day),
        "skim": .new,
        "backlog": .review(dueIn: 30 * day),
    ]

    /// Writes the plan for every sample word of `studyLanguageID` that exists. Returns the lemmas it
    /// gave a state to; empty when the language already had answers.
    @MainActor @discardableResult
    public static func seed(
        into vocabulary: Vocabulary, studyLanguageID: UUID, now: Date = .now, calendar: Calendar = .current
    ) throws -> [String] {
        guard vocabulary.reviewLogs(studyLanguageID: studyLanguageID).isEmpty else { return [] }
        let ids: [(lemma: String, id: UUID, plan: Plan)] = SampleVocabulary.words.compactMap { word in
            guard let plan = plans[word.lemma],
                  let saved = vocabulary.word(key: word.key, studyLanguageID: studyLanguageID) else { return nil }
            return (word.lemma, saved.id, plan)
        }
        let started = ids.filter { if case .new = $0.plan { return false } else { return true } }
        guard !started.isEmpty else { return [] }

        // J5: 8 weeks of past answers, one to three a day spread over the started words, about 1 in 7
        // "Errei", and the queue cleared on 5 of every 7 days. Today has none, so today's limits are free.
        let today = calendar.startOfDay(for: now)
        var counter = 0
        for offset in stride(from: 56, through: 1, by: -1) {
            guard let dayStart = calendar.date(byAdding: .day, value: -offset, to: today) else { continue }
            let answers = 1 + (offset % 3)
            for index in 0..<answers {
                let word = started[counter % started.count]
                counter += 1
                let rating: ReviewRating = counter % 7 == 0 ? .again : (counter % 5 == 0 ? .hard : .good)
                let at = dayStart.addingTimeInterval(TimeInterval(9 * 3_600 + index * 600))
                let log = ReviewLogRecord(
                    wordID: word.id, studyLanguageID: studyLanguageID, rating: rating,
                    stateBefore: offset > 50 ? .new : .review, reviewedAt: at, countsForDay: dayStart,
                    clearedQueue: index == answers - 1 && offset % 7 >= 2, durationSeconds: 8
                )
                let card = ReviewCard(
                    state: .review, step: nil, stability: 10, difficulty: 5,
                    due: at.addingTimeInterval(10 * day), lastReview: at
                )
                try vocabulary.answer(wordID: word.id, card: card, log: log)
            }
        }

        // The states the frames draw, written last so they are the current ones.
        let lastReview = today.addingTimeInterval(-day + 9 * 3_600)
        for word in started {
            let card: ReviewCard
            switch word.plan {
            case .new:
                continue
            case let .learning(dueIn):
                card = ReviewCard(state: .learning, step: 1, stability: 2.3065, difficulty: 2.1, due: now.addingTimeInterval(dueIn), lastReview: lastReview)
            case let .relearning(dueIn):
                card = ReviewCard(state: .relearning, step: 0, stability: 1.2, difficulty: 7.5, due: now.addingTimeInterval(dueIn), lastReview: now.addingTimeInterval(dueIn - 600))
            case let .review(dueIn):
                card = ReviewCard(state: .review, step: nil, stability: 9.5, difficulty: 5.2, due: now.addingTimeInterval(dueIn), lastReview: lastReview)
            }
            let log = ReviewLogRecord(
                wordID: word.id, studyLanguageID: studyLanguageID, rating: .good, stateBefore: .review,
                reviewedAt: lastReview, countsForDay: calendar.startOfDay(for: lastReview), clearedQueue: false,
                durationSeconds: 6
            )
            try vocabulary.answer(wordID: word.id, card: card, log: log)
        }
        return started.map(\.lemma)
    }
}
#endif
