import Capabilities
import Foundation
import SwiftData
import Testing
@testable import Lexicon
@testable import Study
@testable import Translate

/// Where the phrasal and expression slice (S4) meets the card (S2, S3): the dictionary section of a
/// phrasal or an expression (criteria 13, 31) and saving it through `Vocabulary.save`.
@MainActor
@Suite("Phrasal and expression cards: dictionary and save (2a criteria 13, 21, 31)")
struct PhrasalCardTests {
    static let english = Locale.Language(identifier: "en")
    static let portuguese = Locale.Language(identifier: "pt-BR")
    static let pair = LanguagePair(native: portuguese, study: english)

    // Raw entries in the shape `DCSCopyTextDefinition` returns (External behavior).
    static let give = "give | ɡiv | verb 1 freely transfer the possession of something to someone: she gave him the book. PHRASAL VERBS give away 1 (give something away) donate: I gave away all my books. give up 1 cease making an effort; resign oneself to failure: he wasn't the kind to give up easily. 2 part with something. give up on (give up on someone) stop having faith in someone. ORIGIN Old English giefan."
    static let look = "look | lo͝ok | verb 1 direct one's gaze toward someone or something: Mrs. Wright looked at him. PHRASAL VERBS look in make a short visit or call: I will look in on you. look into | ˈlo͝ok into͞o | (look into something) investigate. look something up search for and find a piece of information in a reference book: look it up in the dictionary. ORIGIN Old English lōcian."
    static let backlog = "backlog back·log | ˈbakˌlôɡ, ˈbakˌläɡ | noun an accumulation of something, especially uncompleted work or matters that need to be dealt with: the company took on extra staff to clear the backlog of work. "

    private func targets(_ text: String) -> [WordTarget] {
        WordTarget.all(in: text, language: Self.english)
    }

    /// Fixed entries in place of the system dictionary; records what the card asked for.
    private final class Entries {
        var asked: [String] = []
        let entries: [String: String]
        init(_ entries: [String: String]) { self.entries = entries }
        func entry(_ term: String) -> String? {
            asked.append(term)
            return entries[term]
        }
    }

    // Criterion 31: the first sense of the expression's own entry in "PHRASAL VERBS", cleaned as
    // criterion 13 cleans a word's (no sense number, pronunciation, label or example).
    @Test func phrasalSenseIsCleanedLikeAWord() {
        #expect(DictionaryLookup.phrasalSense(of: "give up", verb: "give", in: Self.give, language: Self.english)
            == "cease making an effort; resign oneself to failure")
        #expect(DictionaryLookup.phrasalSense(of: "give up on", verb: "give", in: Self.give, language: Self.english)
            == "stop having faith in someone")
        #expect(DictionaryLookup.phrasalSense(of: "look in", verb: "look", in: Self.look, language: Self.english)
            == "make a short visit or call")
        #expect(DictionaryLookup.phrasalSense(of: "look into", verb: "look", in: Self.look, language: Self.english)
            == "investigate")
        // Not in the section: the section disappears.
        #expect(DictionaryLookup.phrasalSense(of: "give in", verb: "give", in: Self.give, language: Self.english) == nil)
        #expect(DictionaryLookup.phrasalSense(of: "give up", verb: "give", in: "give verb freely transfer.", language: Self.english) == nil)
    }

    // Criterion 13 for a phrasal: the verb's entry must be in the study language.
    @Test func phrasalSenseInAnotherLanguageIsHidden() {
        #expect(DictionaryLookup.phrasalSense(of: "give up", verb: "give", in: Self.give, language: Self.portuguese) == nil)
    }

    // Criterion 31: a joined phrasal reads its verb's entry, not "give up" itself.
    @Test func phrasalCardReadsTheVerbsEntry() throws {
        let phrasal = try #require(targets("I gave up smoking").first { $0.kind == .phrasal })
        let entries = Entries(["give": Self.give])
        let definition = DictionaryLookup.definition(of: phrasal, language: Self.english, entry: entries.entry)
        #expect(definition == "cease making an effort; resign oneself to failure")
        #expect(entries.asked == ["give"])
        // A pronoun in between ("look it up") is the same phrasal; this entry has no "look up".
        let lookUp = try #require(targets("Please look it up").first { $0.kind == .phrasal })
        #expect(DictionaryLookup.definition(of: lookUp, language: Self.english, entry: Entries(["look": Self.look]).entry) == nil)
        // In a Portuguese study language nothing shows.
        #expect(DictionaryLookup.definition(of: phrasal, language: Self.portuguese, entry: entries.entry) == nil)
    }

    // Criterion 31: a dragged expression that starts with a verb reads that verb's section.
    @Test func draggedExpressionReadsItsFirstVerb() throws {
        let sentence = "We should look into the outage."
        let words = targets(sentence)
        let drag = (sentence as NSString).range(of: "look into")
        let expression = try #require(WordTarget.expression(covering: drag, in: words, text: sentence))
        #expect(expression.title == "look into")
        let entries = Entries(["look": Self.look])
        #expect(DictionaryLookup.definition(of: expression, language: Self.english, entry: entries.entry) == "investigate")
        #expect(entries.asked == ["look"])
    }

    // Criterion 31: an expression without a verb has no dictionary section, and nothing is asked.
    @Test func expressionWithoutAVerbHasNoDictionary() throws {
        let sentence = "We are all on the same page here."
        let expression = try #require(WordTarget.expression(
            covering: (sentence as NSString).range(of: "on the same page"), in: targets(sentence), text: sentence
        ))
        let entries = Entries([:])
        #expect(DictionaryLookup.definition(of: expression, language: Self.english, entry: entries.entry) == nil)
        #expect(entries.asked.isEmpty)
    }

    // Criterion 13 is unchanged for a single word, and "Ver só" (criterion 30) is a word again.
    @Test func wordAndNarrowedVerbReadTheirOwnEntry() throws {
        let backlog = try #require(targets("The backlog kept growing.").first { $0.form == "backlog" })
        let entries = Entries(["backlog": Self.backlog, "give": Self.give])
        #expect(DictionaryLookup.definition(of: backlog, language: Self.english, entry: entries.entry)
            == "an accumulation of something, especially uncompleted work or matters that need to be dealt with")
        let verb = try #require(targets("I gave up smoking").first { $0.kind == .phrasal }?.phrasalVerb)
        #expect(DictionaryLookup.definition(of: verb, language: Self.english, entry: entries.entry)
            == "freely transfer the possession of something to someone")
        #expect(entries.asked == ["backlog", "give"])
    }

    // Criteria 8, 21, 31: a phrasal clicked apart is saved by its key with both parts, and its
    // inflected form in another sentence adds a context to the same word.
    @Test func phrasalSavesByItsKeyWithBothParts() throws {
        let container = try HistoryStoreLocation.makeInMemoryContainer()
        let english = StudyLanguage(nativeLanguage: "pt-BR", studyLanguage: "en", createdAt: .now)
        container.mainContext.insert(english)
        try container.mainContext.save()
        let vocabulary = Vocabulary(container: container, isPersistent: true, save: { try $0.save() })

        let first = "Please look it up"
        let phrasal = try #require(targets(first).first { $0.kind == .phrasal })
        let lookup = try #require(WordLookup(
            target: phrasal, in: first, pair: Self.pair, studyLanguageID: english.id, source: .typed, date: .now
        ))
        let saved = try vocabulary.save(VocabularySave(
            lookup: lookup, translation: "procurar", sentenceTranslation: "Por favor, procure.",
            definition: "search for information"
        ))
        #expect(saved.lemma == "look up")
        #expect(saved.key == "look up")
        #expect(saved.definition == "search for information")
        let occurrence = try #require(try container.mainContext.fetch(FetchDescriptor<Occurrence>()).first)
        #expect(occurrence.form == "look … up")
        #expect(occurrence.formRange == [7, 4, 15, 2])
        #expect(occurrence.imageData == nil)

        let second = "She looked it up."
        let again = try #require(targets(second).first { $0.kind == .phrasal })
        #expect(again.key == "look up")
        let more = try vocabulary.save(VocabularySave(
            lookup: try #require(WordLookup(
                target: again, in: second, pair: Self.pair, studyLanguageID: english.id, source: .typed, date: .now
            )),
            translation: "outra", sentenceTranslation: "Ela procurou o endereço."
        ))
        #expect(more.contextCount == 2)
        #expect(more.translation == "procurar")
        // Criterion 28: both parts underlined, the pronoun between them not.
        let marks = SavedWordMarks.ranges(of: targets(second), savedKeys: vocabulary.savedKeys(studyLanguageID: english.id))
        #expect(marks.map { (second as NSString).substring(with: $0) } == ["looked", "up"])
    }
}
