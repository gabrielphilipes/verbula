import Capabilities
import Foundation
import SwiftData
import Testing
@testable import Lexicon
@testable import Study
@testable import Translate

/// 2b review F2: in O6, saving any word of the sentence concludes the onboarding (criterion 49) and
/// enables "Concluir" (criterion 52), not only the highlighted one.
@MainActor
@Suite("O6 · the sentence has a saved context (2b criteria 49, 52)")
struct FirstTranslationSaveTests {
    static let pair = LanguagePair(native: Locale.Language(identifier: "pt-BR"), study: Locale.Language(identifier: "en"))

    let container: ModelContainer
    let english: StudyLanguage
    let vocabulary: Vocabulary
    let first: FirstTranslation
    let targets: [WordTarget]

    init() throws {
        container = try HistoryStoreLocation.makeInMemoryContainer()
        english = StudyLanguage(nativeLanguage: "pt-BR", studyLanguage: "en", createdAt: .now)
        container.mainContext.insert(english)
        try container.mainContext.save()
        vocabulary = Vocabulary(container: container, isPersistent: true, save: { try $0.save() })
        first = try #require(FirstTranslation.sentence(forStudy: "en"))
        targets = WordTarget.all(in: first.sentence, language: Self.pair.study)
    }

    private func save(_ form: String, in sentence: String) throws {
        let target = try #require(WordTarget.all(in: sentence, language: Self.pair.study).first { $0.form == form })
        let lookup = try #require(WordLookup(
            target: target, in: sentence, pair: Self.pair, studyLanguageID: english.id, source: .typed, date: Date()
        ))
        _ = try vocabulary.save(VocabularySave(lookup: lookup, translation: "x", sentenceTranslation: "y"))
    }

    private var concludes: Bool {
        vocabulary.hasSavedContext(first.sentence, targets: targets, studyLanguageID: english.id)
    }

    @Test func nothingSavedDoesNotConclude() {
        #expect(!concludes)
    }

    // The review's probe 3: "meeting" saved from O6 concludes and enables "Concluir".
    @Test func savingAnotherWordOfTheSentenceConcludes() throws {
        #expect(targets.map(\.form).contains("meeting"))
        try save("meeting", in: first.sentence)
        #expect(concludes)
    }

    @Test func savingTheHighlightedWordConcludes() throws {
        try save(first.word, in: first.sentence)
        #expect(concludes)
    }

    // A word of the sentence saved only from another sentence does not count.
    @Test func sameWordFromAnotherSentenceDoesNotConclude() throws {
        try save("meeting", in: "The meeting starts at noon.")
        #expect(!concludes)
    }
}
