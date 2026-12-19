import Capabilities
import Foundation
import SwiftData
import Testing
@testable import Lexicon
@testable import Study
@testable import Translate

@MainActor
@Suite("Explanation written later, reopening and grouping (2a criteria 17, 20, 24, 25, 27)")
struct VocabularyExplanationTests {
    static let pair = LanguagePair(native: Locale.Language(identifier: "pt-BR"), study: Locale.Language(identifier: "en"))

    let container: ModelContainer
    let store = TestDefaults()

    init() throws {
        container = try HistoryStoreLocation.makeInMemoryContainer()
    }

    private func vocabulary(save: @escaping (ModelContext) throws -> Void = { try $0.save() }) -> Vocabulary {
        Vocabulary(container: container, isPersistent: true, save: save)
    }

    private func language(_ study: String = "en") throws -> UUID {
        let row = StudyLanguage(nativeLanguage: "pt-BR", studyLanguage: study, createdAt: .now)
        container.mainContext.insert(row)
        try container.mainContext.save()
        return row.id
    }

    private func request(_ form: String, in text: String, language: UUID, translation: String = "t",
                         explanation: String? = nil) throws -> VocabularySave {
        let target = try #require(WordTarget.all(in: text, language: Self.pair.study).first { $0.form == form })
        let lookup = try #require(WordLookup(
            target: target, in: text, pair: Self.pair, studyLanguageID: language, source: .typed, date: .now
        ))
        return VocabularySave(lookup: lookup, translation: translation, sentenceTranslation: "s", explanation: explanation)
    }

    // Criterion 17: saved early, the explanation is written when it finishes.
    @Test func finishedExplanationIsWrittenToTheSavedWord() throws {
        let english = try language()
        let vocabulary = vocabulary()
        let saved = try vocabulary.save(try request("backlog", in: "The backlog grew.", language: english))
        #expect(saved.explanation == nil)
        #expect(saved.needsExplanation)
        let revision = vocabulary.revision
        #expect(try vocabulary.saveExplanation("Usado no trabalho.", key: "backlog", studyLanguageID: english))
        #expect(vocabulary.revision == revision + 1)
        let reopened = try #require(vocabulary.word(key: "backlog", studyLanguageID: english))
        #expect(reopened.explanation == "Usado no trabalho.")
        #expect(!reopened.needsExplanation)
        #expect(reopened.contextCount == 1)
    }

    // AD-067: only when the word exists and has no explanation.
    @Test func explanationIsWrittenOnlyOnce() throws {
        let english = try language()
        let vocabulary = vocabulary()
        #expect(try !vocabulary.saveExplanation("x", key: "backlog", studyLanguageID: english))
        try vocabulary.save(try request("backlog", in: "The backlog grew.", language: english, explanation: "Primeira."))
        #expect(try !vocabulary.saveExplanation("Segunda.", key: "backlog", studyLanguageID: english))
        #expect(vocabulary.word(key: "backlog", studyLanguageID: english)?.explanation == "Primeira.")
        // Another study language with the same key is another word.
        #expect(try !vocabulary.saveExplanation("x", key: "backlog", studyLanguageID: UUID()))
        // An empty generation writes nothing.
        try vocabulary.save(try request("outage", in: "The outage ended.", language: english))
        #expect(try !vocabulary.saveExplanation("", key: "outage", studyLanguageID: english))
        #expect(vocabulary.word(key: "outage", studyLanguageID: english)?.explanation == nil)
    }

    // AD-067: "" is an explanation the author removed; it is never generated again.
    @Test func removedExplanationIsNotGeneratedAgain() throws {
        let english = try language()
        let vocabulary = vocabulary()
        try vocabulary.save(try request("backlog", in: "The backlog grew.", language: english, explanation: ""))
        let saved = try #require(vocabulary.word(key: "backlog", studyLanguageID: english))
        #expect(!saved.needsExplanation)
        #expect(try !vocabulary.saveExplanation("x", key: "backlog", studyLanguageID: english))
    }

    // Criterion 17: a failed write keeps the word and its context, without the explanation.
    @Test func failedExplanationWriteKeepsTheWord() throws {
        let english = try language()
        var fail = false
        let vocabulary = vocabulary(save: { context in
            if fail { throw CocoaError(.fileWriteUnknown) }
            try context.save()
        })
        try vocabulary.save(try request("backlog", in: "The backlog grew.", language: english))
        fail = true
        #expect(throws: CocoaError.self) { try vocabulary.saveExplanation("x", key: "backlog", studyLanguageID: english) }
        let saved = try #require(vocabulary.word(key: "backlog", studyLanguageID: english))
        #expect(saved.explanation == nil)
        #expect(saved.contextCount == 1)
    }

    @Test func inMemoryStoreWritesNoExplanation() throws {
        let english = try language()
        #expect(try !Vocabulary(container: container).saveExplanation("x", key: "backlog", studyLanguageID: english))
    }

    // Criterion 20: reopening shows what was saved; a new sentence is not a known context.
    @Test func reopenedWordShowsWhatWasSaved() throws {
        let english = try language()
        let vocabulary = vocabulary()
        try vocabulary.save(VocabularySave(
            lookup: try request("eventually", in: "We eventually scoped it down.", language: english).lookup,
            translation: "no fim, por fim", sentenceTranslation: "s", definition: "in the end", explanation: "Falso cognato."
        ))
        let lookup = try request("eventually", in: "She eventually agreed.", language: english).lookup
        let saved = try #require(vocabulary.word(key: lookup.key, studyLanguageID: english))
        #expect(saved.translation == "no fim, por fim")
        #expect(saved.definition == "in the end")
        #expect(saved.explanation == "Falso cognato.")
        #expect(!saved.hasContext(lookup.sentence))
    }

    // Criterion 24 (Q7): the class is the one of the first save.
    @Test func classOfTheFirstSaveStays() throws {
        let english = try language()
        let vocabulary = vocabulary()
        let verb = try request("run", in: "I run daily.", language: english)
        #expect(verb.lookup.partOfSpeech == .verb)
        try vocabulary.save(verb)
        let noun = try request("run", in: "I went for a long run.", language: english)
        #expect(noun.lookup.partOfSpeech == .noun)
        #expect(noun.lookup.key == verb.lookup.key)
        let saved = try vocabulary.save(noun)
        #expect(saved.partOfSpeech == .verb)
        #expect(saved.contextCount == 2)
    }

    // Criterion 25: archiving the study language and bringing it back with "+" keeps every word.
    @Test func archiveAndAddKeepTheWords() throws {
        let languages = StudyLanguages(container: container, defaults: store.defaults)
        let english = languages.choose(native: "pt-BR", study: "en")
        languages.add(native: "pt-BR", study: "es")
        let vocabulary = vocabulary()
        try vocabulary.save(try request("run", in: "I run daily.", language: english.id))
        try vocabulary.save(try request("ran", in: "She ran home.", language: english.id))
        try vocabulary.save(try request("backlog", in: "The backlog grew.", language: english.id))

        #expect(languages.archive(english.id))
        let back = languages.add(native: "pt-BR", study: "en")
        #expect(back.id == english.id)
        #expect(!back.isArchived)
        #expect(vocabulary.savedKeys(studyLanguageID: english.id) == ["run", "backlog"])
        #expect(vocabulary.word(key: "run", studyLanguageID: english.id)?.contextCount == 2)
        let context = ModelContext(container)
        #expect(try context.fetchCount(FetchDescriptor<WordEntry>()) == 2)
        #expect(try context.fetchCount(FetchDescriptor<Occurrence>()) == 3)
    }

    // Criterion 27: the word goes to the study language the text was translated with, even when
    // another language is active now.
    @Test func savesInTheTextsStudyLanguageNotTheActiveOne() throws {
        let languages = StudyLanguages(container: container, defaults: store.defaults)
        let english = languages.choose(native: "pt-BR", study: "en")
        let spanish = languages.add(native: "pt-BR", study: "es")
        let request = try request("backlog", in: "The backlog grew.", language: english.id)
        languages.activate(spanish.id)
        #expect(languages.active?.id == spanish.id)
        let saved = try vocabulary().save(request)
        #expect(saved.studyLanguageID == english.id)
        #expect(vocabulary().savedKeys(studyLanguageID: spanish.id).isEmpty)
    }
}
