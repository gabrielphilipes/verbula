import AppKit
import Capabilities
import Foundation
import SwiftData
import Testing
@testable import Lexicon
@testable import Study
@testable import Translate
@testable import Writing

@MainActor
@Suite("Salvar a palavra nova (phase 3c criteria 29, 30, 32)")
struct WritingSaveTests {
    static let pair = LanguagePair(native: Locale.Language(identifier: "pt-BR"), study: Locale.Language(identifier: "en"))
    let english = Locale.Language(identifier: "en")

    // MARK: Criterion 29

    @Test(arguments: [
        ("until friday", "by Friday", "by"),
        ("go", "went", "went"),
        ("am needing", "need", "need"),
        ("received", "receive", "receive"),
    ])
    func oneNewWordOffersSave(_ original: String, _ replacement: String, _ word: String) {
        #expect(WritingSave.newWord(original: original, replacement: replacement, language: english)?.word == word)
    }

    @Test(arguments: [
        ("friday", "Friday"),
        ("talk with", "talked to"),
        ("I", "I"),
    ])
    func noOrSeveralNewWordsOfferNothing(_ original: String, _ replacement: String) {
        #expect(WritingSave.newWord(original: original, replacement: replacement, language: english) == nil)
    }

    @Test func savedWordOffersNothing() async {
        let model = FakeWritingModel(["Could you send it until friday?": "Could you send it by Friday?"])
        let document = WritingDocument(pair: Self.pair, model: model)
        document.pause = .seconds(3600)
        document.storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: "Could you send it until friday?")
        document.correctNow()
        await document.settle()
        let correction = try! #require(document.corrections.first)
        #expect(correction.newWord?.word == "by")
        let key = try! #require(correction.newWord?.key)
        #expect(correction.offersSave(savedKeys: []))
        #expect(!correction.offersSave(savedKeys: [key]))
    }

    // MARK: Criterion 30

    @Test func savesTheLemmaInTheCorrectedSentenceWithOriginWriting() async throws {
        let container = try HistoryStoreLocation.makeInMemoryContainer()
        let language = StudyLanguage(nativeLanguage: "pt-BR", studyLanguage: "en", createdAt: .now)
        container.mainContext.insert(language)
        try container.mainContext.save()
        let vocabulary = Vocabulary(container: container, isPersistent: true, now: { .now }, save: { try $0.save() })

        let paragraph = "Yesterday I go to the office."
        let model = FakeWritingModel([paragraph: "Yesterday I went to the office."])
        let document = WritingDocument(pair: Self.pair, model: model)
        document.pause = .seconds(3600)
        document.storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: paragraph)
        document.correctNow()
        await document.settle()
        let correction = try #require(document.corrections.first)
        let found = try #require(document.saveTarget(for: correction.id))
        #expect(found.text == "Yesterday I went to the office.")
        #expect(found.target.form == "went")

        let lookup = try #require(WordLookup(
            target: found.target, in: found.text, pair: Self.pair, studyLanguageID: language.id,
            source: RecordSource(origin: .writing, appName: nil), date: .now
        ))
        let saved = try vocabulary.save(VocabularySave(lookup: lookup, translation: "ir", sentenceTranslation: "Ontem eu fui ao escritório."))
        #expect(saved.lemma == found.target.title)
        #expect(saved.sentences == ["Yesterday I went to the office."])
        #expect(!correction.offersSave(savedKeys: vocabulary.savedKeys(studyLanguageID: language.id)))

        // Criterion 32: J2 reads the origin, filters by it, and the full export writes it.
        let words = vocabulary.words(studyLanguageID: language.id)
        #expect(words.first?.contexts.first?.origin == .writing)
        var filters = VocabularyFilters()
        filters.set(.writing, true)
        #expect(VocabularyList.results(words, matching: VocabularyQuery(text: "", filters: filters), now: .now, calendar: .current).count == 1)
        filters = VocabularyFilters()
        filters.set(.capture, true)
        #expect(VocabularyList.results(words, matching: VocabularyQuery(text: "", filters: filters), now: .now, calendar: .current).isEmpty)

        let out = FileManager.default.temporaryDirectory.appending(path: "writing-export-\(UUID())")
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: out) }
        let export = try FullExport.writeFolder(container: container, into: out, now: .now, timeZone: .current)
        let contexts = try String(contentsOf: export.appending(path: "contexts.csv"), encoding: .utf8)
        #expect(contexts.contains(",writing,,"))
    }

    // MARK: Criterion 32

    @Test func writingOriginNeverNamesAnApp() {
        #expect(RecordOrigin(rawValue: "writing") == .writing)
        #expect(OriginLabel(origin: .writing, appName: "Mail") == .writing)
    }
}
