#if DEBUG
import Capabilities
import Foundation
import ImageIO
import SwiftData
import Testing
@testable import Lexicon
@testable import Study
@testable import Translate

@MainActor
@Suite("Dev sample vocabulary (2a criteria 38, 39; 2b criterion 54)")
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
        // j2-b draws "how", "why", "what" in italics (2b review): Markdown emphasis in the seed.
        #expect(figureOut.explanation?.contains("Combina com *how*, *why*, *what*.") == true)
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

    /// Criterion 54: a word the author saved first keeps its fields and its own context, and gains
    /// the sample contexts it does not have.
    @Test func wordAlreadySavedKeepsItsOwnFieldsAndGainsTheSampleContexts() throws {
        let sentence = "We need to clear the backlog before the release."
        let target = try #require(WordTarget.all(in: sentence, language: Self.english.study).first { $0.form == "backlog" })
        let lookup = try #require(WordLookup(
            target: target, in: sentence, pair: Self.english, studyLanguageID: language.id, source: .typed, date: .now
        ))
        try vocabulary.save(VocabularySave(lookup: lookup, translation: "pendências", sentenceTranslation: "Precisamos zerar as pendências."))

        let result = try SampleVocabulary.seed(into: vocabulary, studyLanguageID: language.id, pair: Self.english)
        #expect(result.added.count == 10)
        let backlog = try #require(vocabulary.word(key: "backlog", studyLanguageID: language.id))
        #expect(backlog.translation == "pendências")
        #expect(backlog.definition == nil)
        #expect(backlog.contextCount == 2)
        #expect(Set(backlog.sentences).contains(sentence))
        #expect(try counts() == (10, contextTotal + 1))
    }

    /// Criterion 54: the three "figure out" contexts of `j2-b`, with their dates, origins and the
    /// capture image only on the 9 Dec one.
    @Test func figureOutHasTheThreeContextsOfJ2B() throws {
        _ = try SampleVocabulary.seed(into: vocabulary, studyLanguageID: language.id, pair: Self.english)
        let entry = try #require(try container.mainContext.fetch(FetchDescriptor<WordEntry>()).first { $0.key == "figure out" })
        let calendar = Calendar(identifier: .gregorian)
        let contexts = entry.occurrences.sorted { $0.createdAt > $1.createdAt }.map {
            (day: calendar.component(.day, from: $0.createdAt), origin: $0.origin, app: $0.sourceAppName, image: $0.imageData != nil)
        }
        #expect(contexts.count == 3)
        #expect(contexts[0].day == 15 && contexts[0].origin == "typed" && contexts[0].app == nil && !contexts[0].image)
        #expect(contexts[1].day == 14 && contexts[1].origin == "selection" && contexts[1].app == "Safari" && !contexts[1].image)
        #expect(contexts[2].day == 9 && contexts[2].origin == "capture" && contexts[2].image)
        #expect(entry.occurrences.sorted { $0.createdAt > $1.createdAt }.map(\.sentence) == [
            "Let me figure out the best time for the call.",
            "We need to figure out why the build keeps failing.",
            "I couldn't figure it out from the error message alone.",
        ])
        let images = try container.mainContext.fetch(FetchDescriptor<Occurrence>()).filter { $0.imageData != nil }
        #expect(images.count == 1)
    }

    /// Criterion 54: the sample capture is drawn when the seed runs and stored as the reduced PNG.
    @Test func captureImageIsAPNGThatFits() throws {
        let image = try #require(SampleVocabulary.captureImage(of: "I couldn't figure it out from the error message alone."))
        #expect(image.width == 760 && image.height == 200)
        _ = try SampleVocabulary.seed(into: vocabulary, studyLanguageID: language.id, pair: Self.english)
        let data = try #require(try container.mainContext.fetch(FetchDescriptor<Occurrence>()).compactMap(\.imageData).first)
        #expect(data.starts(with: [0x89, 0x50, 0x4E, 0x47]))
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let stored = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect(max(stored.width, stored.height) <= CaptureImageReduction.maxSide)
    }

    /// Criterion 54: a sample context removed later (S3 edit) comes back on the next run; the
    /// others are skipped, not doubled.
    @Test func missingSampleContextIsAddedBack() throws {
        let partial = try #require(SampleVocabulary.words.first { $0.lemma == "figure out" })
        let first = try SampleVocabulary.lookup(
            for: partial, in: partial.contexts[1], studyLanguageID: language.id, pair: Self.english
        )
        try vocabulary.save(VocabularySave(lookup: first, translation: partial.translation, sentenceTranslation: partial.contexts[1].sentenceTranslation))

        let result = try SampleVocabulary.seed(into: vocabulary, studyLanguageID: language.id, pair: Self.english)
        #expect(result.added.contains("figure out"))
        #expect(try #require(vocabulary.word(key: "figure out", studyLanguageID: language.id)).contextCount == 3)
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
