#if DEBUG
import Capabilities
import Foundation
import SwiftData
import Testing
@testable import Lexicon
@testable import Study
@testable import Translate

@MainActor
@Suite("Dev sample vocabulary (2a criteria 38, 39)")
struct SampleVocabularyTests {
    static let english = LanguagePair(native: Locale.Language(identifier: "pt-BR"), study: Locale.Language(identifier: "en"))
    static let spanish = LanguagePair(native: Locale.Language(identifier: "pt-BR"), study: Locale.Language(identifier: "es"))

    let container: ModelContainer
    let language: StudyLanguage
    let vocabulary: Vocabulary

    init() throws {
        container = try HistoryStoreLocation.makeInMemoryContainer()
        language = StudyLanguage(nativeLanguage: "pt-BR", studyLanguage: "en", createdAt: .now)
        container.mainContext.insert(language)
        try container.mainContext.save()
        vocabulary = Vocabulary(container: container, isPersistent: true, save: { try $0.save() })
    }

    private func counts() throws -> (words: Int, occurrences: Int) {
        let context = container.mainContext
        return (try context.fetchCount(FetchDescriptor<WordEntry>()), try context.fetchCount(FetchDescriptor<Occurrence>()))
    }

    private var contextTotal: Int { SampleVocabulary.words.map(\.contexts.count).reduce(0, +) }

    @Test func listIsTheFramesWords() {
        #expect(SampleVocabulary.words.map(\.lemma).sorted() == [
            "backlog", "bottleneck", "deploy", "eventually", "figure out",
            "on the same page", "outage", "rely on", "skim", "thorough",
        ])
        #expect(SampleVocabulary.words.allSatisfy { !$0.contexts.isEmpty && !$0.translation.isEmpty })
    }

    @Test func seedSavesEveryWordWithItsContexts() throws {
        let result = try SampleVocabulary.seed(into: vocabulary, studyLanguageID: language.id, pair: Self.english)
        #expect(result.added.count == 10)
        #expect(result.skipped.isEmpty)
        #expect(try counts() == (10, contextTotal))

        let figureOut = try #require(vocabulary.word(key: "figure out", studyLanguageID: language.id))
        #expect(figureOut.lemma == "figure out")
        #expect(figureOut.translation == "descobrir, entender")
        #expect(figureOut.contextCount == 3)
        #expect(figureOut.sentences.first == "I couldn't figure it out from the error message alone.")
        let backlog = try #require(vocabulary.word(key: "backlog", studyLanguageID: language.id))
        #expect(backlog.definition == "An accumulation of uncompleted work or matters needing to be dealt with.")
        #expect(backlog.explanation?.hasPrefix("Usado no trabalho") == true)
        #expect(backlog.partOfSpeech == .noun)

        let split = try #require(try container.mainContext.fetch(FetchDescriptor<Occurrence>()).first {
            $0.sentence.hasPrefix("I couldn't")
        })
        #expect(split.form == "figure … out")
        #expect(split.formRange == [11, 6, 21, 3])
        #expect(split.origin == "capture")
        let eventually = try #require(try container.mainContext.fetch(FetchDescriptor<Occurrence>()).first {
            $0.sentence.hasPrefix("Eventually")
        })
        #expect(eventually.form == "Eventually")
        #expect(eventually.formRange == [0, 10])
    }

    @Test func runningTwiceAddsNothing() throws {
        _ = try SampleVocabulary.seed(into: vocabulary, studyLanguageID: language.id, pair: Self.english)
        let again = try SampleVocabulary.seed(into: vocabulary, studyLanguageID: language.id, pair: Self.english)
        #expect(again.added.isEmpty)
        #expect(again.skipped.count == 10)
        #expect(try counts() == (10, contextTotal))
    }

    @Test func wordAlreadySavedKeepsItsOwnContexts() throws {
        let sentence = "We need to clear the backlog before the release."
        let target = try #require(WordTarget.all(in: sentence, language: Self.english.study).first { $0.form == "backlog" })
        let lookup = try #require(WordLookup(
            target: target, in: sentence, pair: Self.english, studyLanguageID: language.id, source: .typed, date: .now
        ))
        try vocabulary.save(VocabularySave(lookup: lookup, translation: "pendências", sentenceTranslation: "Precisamos zerar as pendências."))

        let result = try SampleVocabulary.seed(into: vocabulary, studyLanguageID: language.id, pair: Self.english)
        #expect(result.skipped == ["backlog"])
        let backlog = try #require(vocabulary.word(key: "backlog", studyLanguageID: language.id))
        #expect(backlog.translation == "pendências")
        #expect(backlog.sentences == [sentence])
        #expect(try counts() == (10, contextTotal))
    }

    @Test func otherStudyLanguageIsRefused() throws {
        #expect(throws: SampleVocabulary.SeedError.notEnglish) {
            try SampleVocabulary.seed(into: vocabulary, studyLanguageID: language.id, pair: Self.spanish)
        }
        #expect(try counts() == (0, 0))
    }

    /// A click on a single sample word in its sentence finds the seeded word (same key and form).
    @Test func singleWordKeysMatchAClick() throws {
        for word in SampleVocabulary.words where !word.lemma.contains(" ") {
            for context in word.contexts {
                let targets = WordTarget.all(in: context.sentence, language: Self.english.study)
                let clicked = try #require(targets.first { $0.form.caseInsensitiveCompare(context.parts[0]) == .orderedSame })
                #expect(clicked.key == word.key, "\(word.lemma)")
            }
        }
    }
}
#endif
