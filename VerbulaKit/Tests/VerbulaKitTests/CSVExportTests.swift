import Foundation
import Testing
@testable import Study

@Suite("CSV format and the active-language CSV (3b criteria 8-11, 10b)")
struct CSVExportTests {
    static let zone = TimeZone(identifier: "America/Sao_Paulo")!

    private func text(_ data: Data) -> String {
        String(decoding: data, as: UTF8.self)
    }

    @Test func bomCommaQuotingAndCRLF() {
        var csv = CSVWriter(header: ["a", "b", "c", "d"], timeZone: Self.zone)
        csv.append([.text("a, b"), .text("diz \"oi\""), .text("linha 1\nlinha 2"), .text("ação")])
        let data = csv.data
        #expect(Array(data.prefix(3)) == [0xEF, 0xBB, 0xBF])
        #expect(text(data) == "\u{FEFF}a,b,c,d\r\n\"a, b\",\"diz \"\"oi\"\"\",\"linha 1\nlinha 2\",ação\r\n")
    }

    @Test func formulaTextGetsAnApostrophe() {
        var csv = CSVWriter(header: ["x", "y", "z", "n"], timeZone: Self.zone)
        csv.append([.text("- informal"), .text("=HYPERLINK(\"x\")"), .text("+1 e @a"), CSVWriter.number(-2.3)])
        let row = text(csv.data).components(separatedBy: "\r\n")[1]
        #expect(row == "'- informal,\"'=HYPERLINK(\"\"x\"\")\",'+1 e @a,-2.3")
        #expect(CSVWriter.protected("@home") == "'@home")
        #expect(CSVWriter.protected("a=b") == "a=b")
    }

    @Test func valuesDatesNumbersBooleansEmpty() {
        let csv = CSVWriter(header: ["d"], timeZone: Self.zone)
        let date = Date(timeIntervalSince1970: 1_797_875_520) // 2026-12-21 14:52 -03:00
        #expect(csv.date(date) == .raw("2026-12-21T14:52:00-03:00"))
        #expect(csv.date(nil) == .raw(nil))
        #expect(CSVWriter.number(2.3) == .raw("2.3"))
        #expect(CSVWriter.bool(true) == .raw("true"))
        #expect(CSVWriter.id(UUID(uuidString: "AAAAAAAA-0000-0000-0000-000000000001")) == .raw("aaaaaaaa-0000-0000-0000-000000000001"))
    }

    @Test func oneRowPerWordWithStatus() {
        let calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = Self.zone; return c }()
        let now = Date(timeIntervalSince1970: 1_797_875_520)
        let day = ReviewDay(now: now, calendar: calendar)
        let context = VocabularyContext(
            sentence: "We had an outage, again.", sentenceTranslation: "Tivemos uma queda.", form: "outage",
            formRanges: [NSRange(location: 10, length: 6)], origin: .typed, sourceAppName: nil, createdAt: now
        )
        let due = now.addingTimeInterval(2 * 86_400)
        let words = [
            VocabularyWord(
                id: UUID(uuidString: "AAAAAAAA-0000-0000-0000-000000000001")!, studyLanguageID: UUID(), key: "outage",
                lemma: "outage", wordClass: .partOfSpeech(.noun), translation: "interrupção", definition: nil,
                explanation: "", createdAt: now, contexts: [context, context],
                review: ReviewCard(state: .review, step: nil, stability: 3, difficulty: 5, due: due, lastReview: now)
            ),
            VocabularyWord(
                studyLanguageID: UUID(), key: "skim", lemma: "skim", wordClass: nil, translation: "ler por cima",
                definition: nil, explanation: nil, createdAt: now, contexts: []
            ),
        ]
        let lines = text(VocabularyCSV.file(words: words, day: day, timeZone: Self.zone)).components(separatedBy: "\r\n")
        #expect(lines[0] == "\u{FEFF}id,lemma,part_of_speech,translation,explanation,sentence,sentence_translation,contexts,saved_at,review_status,next_review")
        #expect(lines[1] == "aaaaaaaa-0000-0000-0000-000000000001,outage,noun,interrupção,,\"We had an outage, again.\",Tivemos uma queda.,2,2026-12-21T14:52:00-03:00,up_to_date,2026-12-23T14:52:00-03:00")
        #expect(lines[2].hasSuffix(",skim,,ler por cima,,,,0,2026-12-21T14:52:00-03:00,new,"))
        #expect(lines.count == 4)
    }

    /// Criterion 8: the rows follow the J2 order (newest context first), whatever order they arrive in.
    @Test func rowsFollowTheJ2Order() {
        func saved(_ lemma: String, daysAgo: Double) -> VocabularyWord {
            let date = Date(timeIntervalSince1970: 1_797_875_520 - daysAgo * 86_400)
            return VocabularyWord(
                studyLanguageID: UUID(), key: lemma, lemma: lemma, wordClass: nil, translation: lemma,
                definition: nil, explanation: nil, createdAt: date, contexts: []
            )
        }
        let day = ReviewDay(now: Date(timeIntervalSince1970: 1_797_875_520), calendar: .current)
        let words = [saved("alpha", daysAgo: 2), saved("bravo", daysAgo: 1), saved("Charlie", daysAgo: 0)]
        let rows = text(VocabularyCSV.file(words: words, day: day, timeZone: Self.zone)).components(separatedBy: "\r\n").dropFirst().dropLast()
        #expect(rows.map { $0.split(separator: ",", omittingEmptySubsequences: false)[1] } == ["Charlie", "bravo", "alpha"])
    }
}
