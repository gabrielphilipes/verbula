import Capabilities
import Foundation
import SwiftData
import Testing
@testable import Lexicon
@testable import Study
@testable import Translate

@MainActor
@Suite("Vocabulary.save, saved marks and the card's rules (2a criteria 6, 8, 21, 22, 26, 28)")
struct VocabularyTests {
    static let pair = LanguagePair(native: Locale.Language(identifier: "pt-BR"), study: Locale.Language(identifier: "en"))
    static let saveDay = Date(timeIntervalSince1970: 1_800_000_000)

    let container: ModelContainer
    let english: StudyLanguage
    let spanish: StudyLanguage

    init() throws {
        container = try HistoryStoreLocation.makeInMemoryContainer()
        english = StudyLanguage(nativeLanguage: "pt-BR", studyLanguage: "en", createdAt: .now)
        spanish = StudyLanguage(nativeLanguage: "pt-BR", studyLanguage: "es", createdAt: .now)
        container.mainContext.insert(english)
        container.mainContext.insert(spanish)
        try container.mainContext.save()
    }

    private func vocabulary(save: @escaping (ModelContext) throws -> Void = { try $0.save() }) -> Vocabulary {
        Vocabulary(container: container, isPersistent: true, now: { Self.saveDay }, save: save)
    }

    private func lookup(
        _ form: String, in text: String, language: UUID? = nil,
        source: RecordSource = .typed, date: Date = Self.saveDay
    ) throws -> WordLookup {
        let target = try #require(WordTarget.all(in: text, language: Self.pair.study).first { $0.form == form })
        return try #require(WordLookup(
            target: target, in: text, pair: Self.pair, studyLanguageID: language ?? english.id,
            source: source, date: date
        ))
    }

    private func counts() throws -> (words: Int, occurrences: Int) {
        let context = container.mainContext
        return (try context.fetchCount(FetchDescriptor<WordEntry>()), try context.fetchCount(FetchDescriptor<Occurrence>()))
    }

    // Criterion 8
    @Test func firstSaveCreatesTheWordAndItsContext() throws {
        let vocabulary = vocabulary()
        let text = "The rollout was delayed. The backlog kept growing. We scoped it down."
        let clicked = Date(timeIntervalSince1970: 1_700_000_000)
        let request = VocabularySave(
            lookup: try lookup("backlog", in: text, source: RecordSource(origin: .selection, appName: "Safari"), date: clicked),
            translation: "acúmulo de pendências",
            sentenceTranslation: "O acúmulo continuou crescendo."
        )
        let saved = try vocabulary.save(request)
        #expect(saved.lemma == "backlog")
        #expect(saved.partOfSpeech == .noun)
        #expect(saved.translation == "acúmulo de pendências")
        #expect(saved.explanation == nil)
        #expect(saved.createdAt == Self.saveDay)
        #expect(saved.contextCount == 1)

        let entry = try #require(try container.mainContext.fetch(FetchDescriptor<WordEntry>()).first)
        #expect(entry.key == "backlog")
        #expect(entry.studyLanguageID == english.id)
        #expect(entry.studyLanguage?.id == english.id)
        let occurrence = try #require(entry.occurrences.first)
        // Three sentences, the word in the second: only the second is kept.
        #expect(occurrence.sentence == "The backlog kept growing.")
        #expect(occurrence.sentenceTranslation == "O acúmulo continuou crescendo.")
        #expect(occurrence.form == "backlog")
        #expect(occurrence.formRange == [4, 7])
        #expect(occurrence.origin == "selection")
        #expect(occurrence.sourceAppName == "Safari")
        #expect(occurrence.createdAt == clicked)
        // Criterion 34: never an image outside P4.
        #expect(occurrence.imageData == nil)
    }

    // Criterion 8 / AD-067: the explanation is written only when it finished.
    @Test func finishedExplanationIsSavedWithTheWord() throws {
        let saved = try vocabulary().save(VocabularySave(
            lookup: try lookup("backlog", in: "The backlog grew."), translation: "acúmulo",
            sentenceTranslation: "O acúmulo cresceu.", definition: "an accumulation", explanation: "Usado no trabalho."
        ))
        #expect(saved.definition == "an accumulation")
        #expect(saved.explanation == "Usado no trabalho.")
    }

    // Criteria 21, 24 and Must never "Perder vocabulário": another form adds a context to the same word.
    @Test func anotherFormAddsAContextAndKeepsTheFields() throws {
        let vocabulary = vocabulary()
        try vocabulary.save(VocabularySave(lookup: try lookup("run", in: "I run daily."), translation: "correr", sentenceTranslation: "Eu corro."))
        let second = try vocabulary.save(VocabularySave(
            lookup: try lookup("ran", in: "She ran home."), translation: "Corri", sentenceTranslation: "Ela correu para casa.",
            definition: "other", explanation: "other"
        ))
        #expect(second.contextCount == 2)
        #expect(second.translation == "correr")
        #expect(second.lemma == "run")
        #expect(second.partOfSpeech == .verb)
        #expect(second.definition == nil)
        #expect(second.explanation == nil)
        #expect(try counts() == (1, 2))
        // "Run" at the start of a sentence is the same card.
        #expect(vocabulary.word(key: try lookup("Run", in: "Run home now.").key, studyLanguageID: english.id)?.id == second.id)
    }

    // Criterion 22
    @Test func aSavedSentenceIsAKnownContext() throws {
        let saved = try vocabulary().save(VocabularySave(
            lookup: try lookup("backlog", in: "The backlog grew."), translation: "acúmulo", sentenceTranslation: "O acúmulo cresceu."
        ))
        #expect(saved.hasContext("  The backlog grew. "))
        #expect(!saved.hasContext("The backlog shrank."))
    }

    // Must never "Palavra no idioma errado": the word goes to the lookup's study language.
    @Test func sameKeyInAnotherLanguageIsAnotherWord() throws {
        let vocabulary = vocabulary()
        try vocabulary.save(VocabularySave(lookup: try lookup("backlog", in: "The backlog grew."), translation: "acúmulo", sentenceTranslation: "x"))
        try vocabulary.save(VocabularySave(
            lookup: try lookup("backlog", in: "The backlog grew.", language: spanish.id), translation: "acúmulo", sentenceTranslation: "x"
        ))
        #expect(try counts() == (2, 2))
        #expect(vocabulary.savedKeys(studyLanguageID: english.id) == ["backlog"])
        #expect(vocabulary.savedKeys(studyLanguageID: spanish.id) == ["backlog"])
        #expect(vocabulary.word(key: "backlog", studyLanguageID: UUID()) == nil)
    }

    @Test func unknownStudyLanguageSavesNothing() throws {
        let vocabulary = vocabulary()
        #expect(throws: VocabularyError.unknownStudyLanguage) {
            try vocabulary.save(VocabularySave(
                lookup: try lookup("backlog", in: "The backlog grew.", language: UUID()), translation: "a", sentenceTranslation: "b"
            ))
        }
        #expect(try counts() == (0, 0))
    }

    // AD-065: a failed write is rolled back and reported; the next try saves once.
    @Test func failedSaveLeavesNothingAndTheRetryWorks() throws {
        var fail = true
        let vocabulary = vocabulary(save: { context in
            if fail { throw CocoaError(.fileWriteUnknown) }
            try context.save()
        })
        let request = VocabularySave(lookup: try lookup("backlog", in: "The backlog grew."), translation: "acúmulo", sentenceTranslation: "x")
        #expect(throws: CocoaError.self) { try vocabulary.save(request) }
        #expect(try counts() == (0, 0))
        #expect(vocabulary.savedKeys(studyLanguageID: english.id).isEmpty)
        fail = false
        #expect(try vocabulary.save(request).contextCount == 1)
        #expect(try counts() == (1, 1))
    }

    // Review F2: a failed save undoes only what it inserted. The shared main context keeps the
    // changes StudyLanguages left there after its own failed save (a new language, an archive mark),
    // and the next save in that new language works.
    @Test func failedSaveKeepsTheContextsOtherPendingChanges() throws {
        let context = container.mainContext
        let french = StudyLanguage(nativeLanguage: "pt-BR", studyLanguage: "fr", createdAt: .now)
        context.insert(french)
        english.archivedAt = .now
        var fail = true
        let vocabulary = vocabulary(save: { context in
            if fail { fail = false; throw CocoaError(.fileWriteOutOfSpace) }
            try context.save()
        })
        let request = VocabularySave(
            lookup: try lookup("backlog", in: "The backlog grew.", language: french.id),
            translation: "acúmulo", sentenceTranslation: "x"
        )
        #expect(throws: CocoaError.self) { try vocabulary.save(request) }
        #expect(try counts() == (0, 0))
        let languages = try context.fetch(FetchDescriptor<StudyLanguage>())
        #expect(Set(languages.map(\.studyLanguage)) == ["en", "es", "fr"])
        #expect(english.archivedAt != nil)
        #expect(french.words.isEmpty)

        #expect(try vocabulary.save(request).contextCount == 1)
        #expect(try counts() == (1, 1))
        // The kept changes reach the disk with that save, as StudyLanguages expects.
        let fresh = ModelContext(container)
        #expect(try fresh.fetchCount(FetchDescriptor<StudyLanguage>()) == 3)
        #expect(try fresh.fetch(FetchDescriptor<StudyLanguage>()).first { $0.studyLanguage == "en" }?.archivedAt != nil)
    }

    // Review F2: a failed save of another context of a saved word removes only that context.
    @Test func failedNewContextKeepsTheSavedWord() throws {
        var fail = false
        let vocabulary = vocabulary(save: { context in
            if fail { throw CocoaError(.fileWriteUnknown) }
            try context.save()
        })
        try vocabulary.save(VocabularySave(lookup: try lookup("backlog", in: "The backlog grew."), translation: "acúmulo", sentenceTranslation: "x"))
        fail = true
        #expect(throws: CocoaError.self) {
            try vocabulary.save(VocabularySave(lookup: try lookup("backlogs", in: "Two backlogs piled up."), translation: "a", sentenceTranslation: "y"))
        }
        #expect(try counts() == (1, 1))
        #expect(vocabulary.word(key: "backlog", studyLanguageID: english.id)?.sentences == ["The backlog grew."])
    }

    // Review F2: a failed explanation write restores only that field.
    @Test func failedExplanationKeepsOtherPendingChanges() throws {
        var fail = false
        let vocabulary = vocabulary(save: { context in
            if fail { throw CocoaError(.fileWriteUnknown) }
            try context.save()
        })
        try vocabulary.save(VocabularySave(lookup: try lookup("backlog", in: "The backlog grew."), translation: "acúmulo", sentenceTranslation: "x"))
        spanish.archivedAt = .now
        fail = true
        #expect(throws: CocoaError.self) { try vocabulary.saveExplanation("Texto.", key: "backlog", studyLanguageID: english.id) }
        #expect(vocabulary.word(key: "backlog", studyLanguageID: english.id)?.explanation == nil)
        #expect(spanish.archivedAt != nil)
        fail = false
        #expect(try vocabulary.saveExplanation("Texto.", key: "backlog", studyLanguageID: english.id))
    }

    @Test func inMemoryStoreNeverSaves() throws {
        let vocabulary = Vocabulary(container: container)
        #expect(!vocabulary.isPersistent)
        #expect(throws: VocabularyError.notPersistent) {
            try vocabulary.save(VocabularySave(lookup: try lookup("backlog", in: "The backlog grew."), translation: "a", sentenceTranslation: "b"))
        }
    }

    // Criterion 28
    @Test func savedMarksFollowTheLemma() throws {
        let vocabulary = vocabulary()
        let text = "She ran home and ran back."
        let targets = WordTarget.all(in: text, language: Self.pair.study)
        #expect(SavedWordMarks.ranges(of: targets, savedKeys: vocabulary.savedKeys(studyLanguageID: english.id)).isEmpty)
        let revision = vocabulary.revision
        try vocabulary.save(VocabularySave(lookup: try lookup("run", in: "I run daily."), translation: "correr", sentenceTranslation: "x"))
        #expect(vocabulary.revision == revision + 1)
        let marks = SavedWordMarks.ranges(of: targets, savedKeys: vocabulary.savedKeys(studyLanguageID: english.id))
        #expect(marks.map { (text as NSString).substring(with: $0) } == ["ran", "ran"])
        // Every part of an expression in parts is marked.
        let phrasal = WordTarget(
            ranges: [NSRange(location: 2, length: 4), NSRange(location: 7, length: 2)], form: "gave … up",
            title: "give up", partOfSpeech: nil, key: "give up", sentenceRange: NSRange(location: 0, length: 9)
        )
        #expect(SavedWordMarks.ranges(of: [phrasal], savedKeys: ["give up"]) == phrasal.ranges)
    }

    // Criterion 6
    @Test func isolatedTranslationStartsLikeTheWord() {
        #expect(WordCard.isolatedTranslation("Descobrir", of: "figure out") == "descobrir")
        #expect(WordCard.isolatedTranslation(" trabalho em atraso ", of: "backlog") == "trabalho em atraso")
        #expect(WordCard.isolatedTranslation("Londres", of: "London") == "Londres")
        #expect(WordCard.isolatedTranslation("API", of: "api") == "API")
        #expect(WordCard.isolatedTranslation("", of: "x") == "")
    }
}

@MainActor
@Suite("Card closes before the pair empties the panel (2a criterion 26)")
struct WordCardPairSwitchTests {
    @Test func hookRunsAfterRecordingAndBeforeEmptying() async {
        let provider = FakeProvider()
        let pair = LanguagePair(native: Locale.Language(identifier: "pt"), study: Locale.Language(identifier: "en"))
        let controller = TranslationController(
            pair: pair, provider: provider, detector: DirectionDetector(), capabilities: FakeSystem().capabilities
        )
        controller.textChanged("Hello", pasted: true)
        #expect(await eventually { provider.calls.count == 1 })
        provider.respond(0, with: .success("Olá"))
        #expect(await eventually { controller.translation == "Olá" })

        var events: [String] = []
        controller.onWillChangePair = { events.append("record") }
        controller.onWillEmptyForNewPair = { events.append("close card, translation: \(controller.translation ?? "nil")") }
        controller.setPair(pair)
        #expect(events.isEmpty)
        controller.setPair(LanguagePair(native: Locale.Language(identifier: "pt"), study: Locale.Language(identifier: "es")))
        #expect(events == ["record", "close card, translation: Olá"])
        #expect(controller.translation == nil)
    }
}

@MainActor
@Suite("Lento (2a criterion 7, AD-061)")
struct SlowSpeechTests {
    @Test func slowIsAtLeastOneAndAHalfTimesLonger() async throws {
        guard let voice = LanguageCapabilities.system.voiceLanguage(for: Locale.Language(identifier: "en")) else { return }
        let normal = try #require(await SlowSpeech.synthesize("postponed until further notice", voiceLanguage: voice))
        let slow = try SlowSpeech.stretch(normal)
        #expect(SlowSpeech.duration(of: normal) > 0.5)
        #expect(SlowSpeech.duration(of: slow) >= 1.5 * SlowSpeech.duration(of: normal))
        // The stretched audio is speech, not silence.
        let samples = try #require(slow.floatChannelData?[0])
        let peak = (0..<Int(slow.frameLength)).reduce(Float(0)) { max($0, abs(samples[$1])) }
        #expect(peak > 0.05)
    }

    @Test func noVoiceGivesNoAudio() async {
        #expect(await SlowSpeech.synthesize("x", voiceLanguage: "zz-ZZ") == nil)
    }
}
