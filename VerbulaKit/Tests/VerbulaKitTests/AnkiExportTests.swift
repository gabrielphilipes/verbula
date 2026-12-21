import Foundation
import Testing
@testable import Study
@testable import Lexicon
@testable import Translate

@Suite("Anki export (3b criteria 2-5, door 1)")
struct AnkiExportTests {
    static let id = UUID(uuidString: "11111111-AAAA-1111-1111-111111111111")!

    static func context(_ sentence: String, parts: [String], translation: String = "Preciso descobrir.") -> VocabularyContext {
        let text = sentence as NSString
        var from = 0
        let ranges = parts.map { part -> NSRange in
            let range = text.range(of: part, range: NSRange(location: from, length: text.length - from))
            from = NSMaxRange(range)
            return range
        }
        return VocabularyContext(
            sentence: sentence, sentenceTranslation: translation, form: parts.joined(separator: " … "),
            formRanges: ranges, origin: .typed, sourceAppName: nil, createdAt: .now
        )
    }

    static func word(
        lemma: String = "figure out", wordClass: VocabularyClass? = .phrasalVerb, explanation: String? = "Entender algo.",
        contexts: [VocabularyContext]
    ) -> VocabularyWord {
        VocabularyWord(
            id: id, studyLanguageID: UUID(), key: lemma, lemma: lemma, wordClass: wordClass,
            translation: "descobrir, entender", definition: nil, explanation: explanation,
            createdAt: .now, contexts: contexts
        )
    }

    static func name(_ wordClass: VocabularyClass) -> String { wordClass == .phrasalVerb ? "phrasal verb" : "verbo" }

    @Test func headersAndOneLinePerWord() {
        let words = [Self.word(contexts: [Self.context("I need to figure it out before the call.", parts: ["figure", "out"])])]
        let file = AnkiExport.file(words: words, studyLanguage: "Inglês", className: Self.name)
        let lines = file.split(separator: "\n", omittingEmptySubsequences: false)
        #expect(Array(lines.prefix(5)) == ["#separator:tab", "#html:true", "#guid column:1", "#tags column:4", "#deck:Verbula::Inglês"])
        #expect(lines.count == 7) // 5 headers, 1 word, final empty after the last \n
        let fields = lines[5].split(separator: "\t", omittingEmptySubsequences: false)
        #expect(fields.count == 4)
        #expect(fields[0] == "verbula-11111111-aaaa-1111-1111-111111111111")
        #expect(fields[1] == "I need to <b>figure</b> it <b>out</b> before the call.")
        #expect(fields[2] == "figure out<br>phrasal verb<br>descobrir, entender<br>Preciso descobrir.<br>Entender algo.")
        #expect(fields[3] == "verbula")
        #expect(!file.hasPrefix("\u{FEFF}"))
    }

    /// Criterion 2: the notes follow the J2 order (newest context first), whatever order they arrive in.
    @Test func notesFollowTheJ2Order() {
        func saved(_ lemma: String, daysAgo: Double) -> VocabularyWord {
            let date = Date(timeIntervalSince1970: 1_797_875_520 - daysAgo * 86_400)
            let context = VocabularyContext(
                sentence: "\(lemma).", sentenceTranslation: "", form: lemma, formRanges: [NSRange(location: 0, length: (lemma as NSString).length)],
                origin: .typed, sourceAppName: nil, createdAt: date
            )
            return VocabularyWord(
                studyLanguageID: UUID(), key: lemma, lemma: lemma, wordClass: nil, translation: lemma,
                definition: nil, explanation: nil, createdAt: date, contexts: [context]
            )
        }
        let file = AnkiExport.file(
            words: [saved("alpha", daysAgo: 2), saved("bravo", daysAgo: 1), saved("Charlie", daysAgo: 0)],
            studyLanguage: "Inglês", className: Self.name
        )
        let lemmas = file.split(separator: "\n").dropFirst(5).map { $0.split(separator: "\t")[2].components(separatedBy: "<br>")[0] }
        #expect(lemmas == ["Charlie", "bravo", "alpha"])
    }

    @Test func backOmitsWhatIsMissing() {
        let word = Self.word(wordClass: nil, explanation: "", contexts: [Self.context("Figure.", parts: ["Figure"])])
        #expect(AnkiExport.back(word, className: Self.name) == "figure out<br>descobrir, entender<br>Preciso descobrir.")
    }

    @Test func escapesHTMLQuotesTabsAndBreaks() {
        #expect(AnkiExport.field("R&D < 5 > 2") == "R&amp;D &lt; 5 &gt; 2")
        #expect(AnkiExport.field("a\nb\r\nc\rd") == "a<br>b<br>c<br>d")
        #expect(AnkiExport.field("a\tb") == "a b")
        let word = Self.word(contexts: [Self.context("\"I need to figure it out.", parts: ["figure", "out"])])
        #expect(AnkiExport.front(word) == "&quot;I need to <b>figure</b> it <b>out</b>.")
        let line = AnkiExport.file(words: [word], studyLanguage: "Inglês", className: Self.name)
        #expect(!line.contains("\""))
    }

    @Test func guidIsStable() {
        let word = Self.word(contexts: [])
        let a = AnkiExport.file(words: [word], studyLanguage: "Inglês", className: Self.name)
        let b = AnkiExport.file(words: [word], studyLanguage: "Inglês", className: Self.name)
        #expect(a == b)
        #expect(AnkiExport.front(word) == "figure out")
    }
}
