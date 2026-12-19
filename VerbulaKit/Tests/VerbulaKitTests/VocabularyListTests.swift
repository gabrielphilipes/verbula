import Capabilities
import Foundation
import SwiftData
import Testing
@testable import Lexicon
@testable import Study
@testable import Translate

@MainActor
@Suite("J2 list: words, order, search and count (2b criteria 2, 4, 6, 7, 11, 13)")
struct VocabularyListTests {
    static let pair = LanguagePair(native: Locale.Language(identifier: "pt-BR"), study: Locale.Language(identifier: "en"))
    static let now = Date(timeIntervalSince1970: 1_800_000_000)
    static let day: TimeInterval = 86_400

    let container: ModelContainer
    let english: StudyLanguage
    let spanish: StudyLanguage
    /// English studied from Spanish: same study language, another native.
    let englishFromSpanish: StudyLanguage

    init() throws {
        container = try HistoryStoreLocation.makeInMemoryContainer()
        english = StudyLanguage(nativeLanguage: "pt-BR", studyLanguage: "en", createdAt: .now)
        spanish = StudyLanguage(nativeLanguage: "pt-BR", studyLanguage: "es", createdAt: .now)
        englishFromSpanish = StudyLanguage(nativeLanguage: "es", studyLanguage: "en", createdAt: .now)
        for language in [english, spanish, englishFromSpanish] { container.mainContext.insert(language) }
        try container.mainContext.save()
    }

    private func vocabulary() -> Vocabulary {
        Vocabulary(container: container, isPersistent: true, now: { Self.now }, save: { try $0.save() })
    }

    private func save(
        _ form: String, in text: String, into vocabulary: Vocabulary, translation: String = "t",
        sentenceTranslation: String = "x", date: Date = Self.now, language: UUID? = nil
    ) throws {
        let target = try #require(WordTarget.all(in: text, language: Self.pair.study).first { $0.form == form })
        let lookup = try #require(WordLookup(
            target: target, in: text, pair: Self.pair, studyLanguageID: language ?? english.id,
            source: .typed, date: date
        ))
        try vocabulary.save(VocabularySave(lookup: lookup, translation: translation, sentenceTranslation: sentenceTranslation))
    }

    /// A phrasal saved from `text`, with its parts as they appear there (as `SampleVocabulary` does).
    private func savePhrasal(
        _ lemma: String, parts: [String], in text: String, into vocabulary: Vocabulary,
        translation: String = "t", sentenceTranslation: String = "x", date: Date = Self.now
    ) throws {
        let utf16 = text as NSString
        var ranges: [NSRange] = []
        for part in parts {
            let from = ranges.last.map(NSMaxRange) ?? 0
            ranges.append(utf16.range(of: part, range: NSRange(location: from, length: utf16.length - from)))
        }
        let target = WordTarget(
            ranges: ranges, form: parts.joined(separator: " … "), title: lemma, partOfSpeech: .verb,
            key: lemma, sentenceRange: NSRange(location: 0, length: utf16.length), kind: .phrasal
        )
        let lookup = try #require(WordLookup(
            target: target, in: text, pair: Self.pair, studyLanguageID: english.id, source: .typed, date: date
        ))
        try vocabulary.save(VocabularySave(lookup: lookup, translation: translation, sentenceTranslation: sentenceTranslation))
    }

    private static func word(
        _ lemma: String, translation: String = "t", latest: Date, contexts: [VocabularyContext] = []
    ) -> VocabularyWord {
        let context = VocabularyContext(
            sentence: "s", sentenceTranslation: "x", form: lemma, formRanges: [], origin: .typed,
            sourceAppName: nil, createdAt: latest
        )
        return VocabularyWord(
            studyLanguageID: UUID(), key: lemma.lowercased(), lemma: lemma, wordClass: nil, translation: translation,
            definition: nil, explanation: nil, createdAt: latest, contexts: contexts.isEmpty ? [context] : contexts
        )
    }

    // MARK: Criterion 2 - count

    @Test func countIsTheWordsOfTheActiveStudyLanguageOnly() throws {
        let vocabulary = vocabulary()
        #expect(vocabulary.wordCount(studyLanguageID: english.id) == 0)
        try save("backlog", in: "The backlog grew.", into: vocabulary)
        #expect(vocabulary.wordCount(studyLanguageID: english.id) == 1)
        // A second context of the same word is not another word.
        try save("backlog", in: "Our backlog is huge.", into: vocabulary)
        try save("deploy", in: "We deploy on Fridays.", into: vocabulary)
        // Other study language, and the same study language from another native.
        try save("backlog", in: "The backlog grew.", into: vocabulary, language: spanish.id)
        try save("outage", in: "The outage lasted an hour.", into: vocabulary, language: englishFromSpanish.id)
        #expect(vocabulary.wordCount(studyLanguageID: english.id) == 2)
        #expect(vocabulary.words(studyLanguageID: english.id).count == 2)
        #expect(vocabulary.wordCount(studyLanguageID: spanish.id) == 1)
        #expect(vocabulary.wordCount(studyLanguageID: englishFromSpanish.id) == 1)
    }

    // MARK: Criterion 4 - order

    @Test func newestContextFirst() throws {
        let vocabulary = vocabulary()
        try save("backlog", in: "The backlog grew.", into: vocabulary, date: Self.now.addingTimeInterval(-30 * Self.day))
        try save("deploy", in: "We deploy on Fridays.", into: vocabulary, date: Self.now.addingTimeInterval(-Self.day))
        var list = VocabularyList.results(vocabulary.words(studyLanguageID: english.id), matching: VocabularyQuery())
        #expect(list.map(\.lemma) == ["deploy", "backlog"])
        // "backlog", saved a month ago, gets a new context now: it goes first.
        try save("backlog", in: "Our backlog is huge.", into: vocabulary, date: Self.now)
        list = VocabularyList.results(vocabulary.words(studyLanguageID: english.id), matching: VocabularyQuery())
        #expect(list.map(\.lemma) == ["backlog", "deploy"])
    }

    @Test func tieByLemmaIgnoringCaseAndDiacritics() {
        let words = [
            Self.word("skim", latest: Self.now),
            Self.word("Éclair", latest: Self.now),
            Self.word("deploy", latest: Self.now),
            Self.word("backlog", latest: Self.now.addingTimeInterval(-60)),
        ]
        #expect(VocabularyList.sorted(words).map(\.lemma) == ["deploy", "Éclair", "skim", "backlog"])
    }

    // MARK: Criterion 6 - contexts newest first, split forms

    @Test func contextsAreNewestFirstWithTheirRanges() throws {
        let vocabulary = vocabulary()
        try savePhrasal("figure out", parts: ["figure out"], in: "We need to figure out why.", into: vocabulary, date: Self.now.addingTimeInterval(-Self.day))
        try savePhrasal("figure out", parts: ["figure", "out"], in: "I couldn't figure it out alone.", into: vocabulary, date: Self.now)
        let word = try #require(vocabulary.words(studyLanguageID: english.id).first)
        #expect(word.lemma == "figure out")
        #expect(word.contexts.map(\.sentence) == ["I couldn't figure it out alone.", "We need to figure out why."])
        // The split form keeps its two parts ("figure" and "out").
        let split = word.contexts[0]
        let sentence = split.sentence as NSString
        #expect(split.formRanges.map { sentence.substring(with: $0) } == ["figure", "out"])
        #expect(word.contexts[1].formRanges.map { (word.contexts[1].sentence as NSString).substring(with: $0) } == ["figure out"])
        #expect(word.latestDate == Self.now)
    }

    @Test func badRangesAreDropped() {
        let occurrence = Occurrence(
            sentence: "Run.", sentenceTranslation: "Corra.", form: "Run", formRange: [0, 3, 2, 9, 1],
            origin: "capture", sourceAppName: nil, createdAt: Self.now
        )
        let context = VocabularyContext(occurrence)
        #expect(context.formRanges == [NSRange(location: 0, length: 3)])
        #expect(context.origin == .capture)
    }

    // MARK: Criterion 7 - sections that disappear

    @Test func emptyExplanationAndDefinitionAreHidden() {
        func word(definition: String?, explanation: String?) -> VocabularyWord {
            VocabularyWord(
                studyLanguageID: UUID(), key: "run", lemma: "run", wordClass: nil, translation: "correr",
                definition: definition, explanation: explanation, createdAt: Self.now, contexts: []
            )
        }
        #expect(word(definition: nil, explanation: nil).shownExplanation == nil)
        #expect(word(definition: nil, explanation: "").shownExplanation == nil)
        #expect(word(definition: nil, explanation: "Comum.").shownExplanation == "Comum.")
        #expect(word(definition: nil, explanation: nil).shownDefinition == nil)
        #expect(word(definition: "  ", explanation: nil).shownDefinition == nil)
        #expect(word(definition: "move fast", explanation: nil).shownDefinition == "move fast")
    }

    @Test func classOfASavedWord() {
        #expect(VocabularyClass(stored: nil, key: "on the same page") == nil)
        #expect(VocabularyClass(stored: "noun", key: "backlog") == .partOfSpeech(.noun))
        #expect(VocabularyClass(stored: "verb", key: "run") == .partOfSpeech(.verb))
        // A 2a phrasal is saved as a verb with a two-word key (AD-089).
        #expect(VocabularyClass(stored: "verb", key: "figure out") == .phrasalVerb)
        #expect(VocabularyClass(stored: "phrasalVerb", key: "figure out") == .phrasalVerb)
        #expect(VocabularyClass(stored: "expression", key: "on the same page") == .expression)
        #expect(VocabularyClass(stored: "something else", key: "x") == nil)
        for wordClass in VocabularyClass.all {
            #expect(VocabularyClass(stored: wordClass.storedValue, key: "word") == wordClass)
        }
        #expect(VocabularyClass.all.count == 12)
    }

    // MARK: Criterion 11 - search

    @Test func searchFindsLemmaFormTranslationSentenceAndItsTranslation() throws {
        let vocabulary = vocabulary()
        try save(
            "postponed", in: "The meeting was postponed.", into: vocabulary,
            translation: "adiar", sentenceTranslation: "A reunião foi adiada."
        )
        try savePhrasal(
            "figure out", parts: ["figured out"], in: "She figured out the bug.", into: vocabulary,
            translation: "descobrir", sentenceTranslation: "Ela descobriu o bug."
        )
        try save("backlog", in: "Our backlog keeps growing.", into: vocabulary, translation: "pendências", sentenceTranslation: "Nossas pendências crescem.")
        let words = vocabulary.words(studyLanguageID: english.id)
        func search(_ text: String) -> [String] {
            VocabularyList.results(words, matching: VocabularyQuery(text: text)).map(\.lemma).sorted()
        }
        // Accents and case ignored, in the sentence translation.
        #expect(search("reuniao") == ["postpone"])
        // The form found in the text.
        #expect(search("FIGURED") == ["figure out"])
        // The word's translation.
        #expect(search("descobrir") == ["figure out"])
        // The lemma, in the middle of the word.
        #expect(search("acklo") == ["backlog"])
        // The sentence in the study language.
        #expect(search("keeps growing") == ["backlog"])
        // Empty or only spaces: everything.
        #expect(search("") == ["backlog", "figure out", "postpone"])
        #expect(search("   ") == ["backlog", "figure out", "postpone"])
        // No match: nothing.
        #expect(search("zzz").isEmpty)
    }

    // MARK: Criterion 13 - live refresh

    @Test func aSaveIsSeenByTheNextRead() throws {
        let vocabulary = vocabulary()
        try save("backlog", in: "The backlog grew.", into: vocabulary)
        let before = vocabulary.words(studyLanguageID: english.id)
        #expect(before.count == 1)
        let revision = vocabulary.revision
        try save("deploy", in: "We deploy on Fridays.", into: vocabulary)
        #expect(vocabulary.revision > revision)
        #expect(vocabulary.words(studyLanguageID: english.id).map(\.lemma).sorted() == ["backlog", "deploy"])
        #expect(vocabulary.wordCount(studyLanguageID: english.id) == 2)
        // A finished explanation written later is seen too.
        let key = try #require(vocabulary.words(studyLanguageID: english.id).first { $0.lemma == "deploy" }).key
        try vocabulary.saveExplanation("Comum no trabalho.", key: key, studyLanguageID: english.id)
        #expect(vocabulary.words(studyLanguageID: english.id).first { $0.lemma == "deploy" }?.shownExplanation == "Comum no trabalho.")
    }

    @Test func imageIsReadOnlyForItsContext() throws {
        let entry = WordEntry(
            studyLanguageID: english.id, key: "outage", lemma: "outage", partOfSpeech: "noun",
            translation: "interrupção", definition: nil, explanation: nil, createdAt: Self.now
        )
        let withImage = Occurrence(
            sentence: "The outage lasted.", sentenceTranslation: "x", form: "outage", formRange: [4, 6],
            origin: "capture", sourceAppName: nil, createdAt: Self.now, imageData: Data([1, 2, 3])
        )
        let without = Occurrence(
            sentence: "Another outage.", sentenceTranslation: "x", form: "outage", formRange: [8, 6],
            origin: "typed", sourceAppName: nil, createdAt: Self.now
        )
        container.mainContext.insert(entry)
        entry.studyLanguage = english
        for occurrence in [withImage, without] {
            container.mainContext.insert(occurrence)
            occurrence.word = entry
        }
        try container.mainContext.save()
        let vocabulary = vocabulary()
        #expect(vocabulary.imageData(occurrenceID: withImage.id) == Data([1, 2, 3]))
        #expect(vocabulary.imageData(occurrenceID: without.id) == nil)
        #expect(vocabulary.imageData(occurrenceID: UUID()) == nil)
    }
}
