import Foundation

/// Phase 3b S2 (criteria 8, 9; door 2, AD-130): one row per word of the active study language, in the
/// J2 order, for a spreadsheet.
public enum VocabularyCSV {
    public static let header = [
        "id", "lemma", "part_of_speech", "translation", "explanation", "sentence", "sentence_translation",
        "contexts", "saved_at", "review_status", "next_review",
    ]

    public static func file(words: [VocabularyWord], day: ReviewDay, timeZone: TimeZone = .autoupdatingCurrent) -> Data {
        var csv = CSVWriter(header: header, timeZone: timeZone)
        for word in VocabularyList.sorted(words) {
            let context = word.contexts.first
            csv.append([
                CSVWriter.id(word.id),
                .text(word.lemma),
                .raw(word.wordClass?.storedValue),
                .text(word.translation),
                .text(word.shownExplanation),
                .text(context?.sentence),
                .text(context?.sentenceTranslation),
                CSVWriter.number(word.contexts.count),
                csv.date(word.createdAt),
                .raw(status(word.review, day: day)),
                csv.date(word.review?.due),
            ])
        }
        return csv.data
    }

    /// Criterion 9: the J2 status as a stable code (Assumptions).
    static func status(_ card: ReviewCard?, day: ReviewDay) -> String {
        switch ReviewStatus.of(card, day: day) {
        case .new: "new"
        case .dueToday: "due_today"
        case .learning: "learning"
        case .upToDate: "up_to_date"
        }
    }
}
