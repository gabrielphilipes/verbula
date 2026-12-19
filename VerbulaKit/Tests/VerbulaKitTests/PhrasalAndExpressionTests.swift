import Capabilities
import Foundation
import Testing
@testable import Lexicon
@testable import Study

@Suite("Phrasal verbs and dragged expressions (2a criteria 28-31)")
struct PhrasalAndExpressionTests {
    static let english = Locale.Language(identifier: "en")
    static let portuguese = Locale.Language(identifier: "pt-BR")

    private func targets(_ text: String, _ language: Locale.Language = english) -> [WordTarget] {
        WordTarget.all(in: text, language: language)
    }

    private func text(_ text: String, _ ranges: [NSRange]) -> [String] {
        ranges.map { (text as NSString).substring(with: $0) }
    }

    private func range(of word: String, in text: String) -> NSRange {
        (text as NSString).range(of: word)
    }

    // Criterion 29: "I gave up smoking" → "give up".
    @Test func verbAndParticleAreOneTarget() throws {
        let sentence = "I gave up smoking"
        let words = targets(sentence)
        #expect(words.map(\.form) == ["I", "gave up", "smoking"])
        let phrasal = try #require(words.first { $0.kind == .phrasal })
        #expect(phrasal.title == "give up")
        #expect(phrasal.key == "give up")
        #expect(phrasal.partOfSpeech == .verb)
        #expect(text(sentence, phrasal.ranges) == ["gave up"])
        // Clicking either word opens the phrasal.
        #expect(WordTarget.at(range(of: "gave", in: sentence).location, in: words) == phrasal)
        #expect(WordTarget.at(range(of: "up", in: sentence).location + 1, in: words) == phrasal)
        #expect(phrasal.phrasalVerb?.title == "give")
        #expect(phrasal.phrasalVerb?.form == "gave")
        #expect(phrasal.dictionaryVerb == "give")
    }

    // "Please look it up" → "look up" (form "look … up"); "it" stays a word.
    @Test func onePronounBetween() throws {
        let sentence = "Please look it up"
        let words = targets(sentence)
        let phrasal = try #require(words.first { $0.kind == .phrasal })
        #expect(phrasal.title == "look up")
        #expect(phrasal.form == "look … up")
        #expect(text(sentence, phrasal.ranges) == ["look", "up"])
        #expect(words.map(\.form) == ["Please", "look … up", "it"])
        #expect(WordTarget.at(range(of: "it", in: sentence).location, in: words)?.form == "it")
        #expect(WordTarget.at(range(of: "up", in: sentence).location, in: words) == phrasal)
        let lookup = try #require(WordLookup(
            target: phrasal, in: sentence, pair: LanguagePair(native: Self.portuguese, study: Self.english),
            studyLanguageID: UUID(), source: .typed, date: .now
        ))
        #expect(lookup.formRange == [7, 4, 15, 2])
        // Criterion 30: "Ver só “look”" keeps the sentence and points at the verb.
        let verb = try #require(phrasal.phrasalVerb)
        let narrowed = lookup.narrowed(to: verb)
        #expect(narrowed.title == "look")
        #expect(narrowed.partOfSpeech == .verb)
        #expect(narrowed.sentence == lookup.sentence)
        #expect(narrowed.formRange == [7, 4])
        #expect(narrowed.studyLanguageID == lookup.studyLanguageID)
    }

    @Test func narrowedInALaterSentence() throws {
        let text = "Hi there. I gave up smoking."
        let phrasal = try #require(targets(text).first { $0.kind == .phrasal })
        let lookup = try #require(WordLookup(
            target: phrasal, in: text, pair: LanguagePair(native: Self.portuguese, study: Self.english),
            studyLanguageID: UUID(), source: .typed, date: .now
        ))
        #expect(lookup.sentence == "I gave up smoking.")
        #expect(lookup.formRange == [2, 7])
        #expect(lookup.narrowed(to: try #require(phrasal.phrasalVerb)).formRange == [2, 4])
    }

    @Test func planeTookOff() throws {
        let phrasal = try #require(targets("The plane took off").first { $0.kind == .phrasal })
        #expect(phrasal.title == "take off")
        #expect(phrasal.form == "took off")
    }

    // "to" is never the particle; "figure it out" stays apart.
    @Test func notJoined() {
        let need = targets("We need to fix it")
        #expect(need.allSatisfy { $0.kind == .word })
        #expect(need.first { $0.form == "need" }?.title == "need")
        let figure = targets("figure it out")
        #expect(figure.map(\.form) == ["figure", "it", "out"])
        #expect(figure.allSatisfy { $0.kind == .word })
    }

    @Test func onlyInEnglish() {
        #expect(targets("Ele desistiu de fumar", Self.portuguese).allSatisfy { $0.kind == .word })
    }

    // Criterion 31: "on the same page" → its card, without a class.
    @Test func draggedExpression() throws {
        let sentence = "We are all on the same page here."
        let words = targets(sentence)
        let drag = range(of: "on the same page", in: sentence)
        let expression = try #require(WordTarget.expression(covering: drag, in: words, text: sentence))
        #expect(expression.kind == .expression)
        #expect(expression.title == "on the same page")
        #expect(expression.key == "on the same page")
        #expect(expression.form == "on the same page")
        #expect(expression.partOfSpeech == nil)
        #expect(expression.ranges == [drag])
        #expect(expression.dictionaryVerb == nil)
        // A drag that only touches the edges of words takes the whole words.
        let partial = NSRange(location: drag.location + 1, length: drag.length - 2)
        #expect(WordTarget.expression(covering: partial, in: words, text: sentence)?.title == "on the same page")
    }

    @Test func dragAcrossSentencesKeepsTheFirst() throws {
        let text = "Ship the fix today. Then rest."
        let drag = NSRange(location: range(of: "fix", in: text).location, length: range(of: "Then", in: text).location + 4 - range(of: "fix", in: text).location)
        let expression = try #require(WordTarget.expression(covering: drag, in: targets(text), text: text))
        #expect(expression.form == "fix today")
        #expect(expression.title == "fix today")
    }

    @Test func nineWordsKeepTheFirstEight() throws {
        let text = "red cats eat green apples while blue dogs sleep"
        let words = targets(text)
        let drag = NSRange(location: 0, length: (text as NSString).length)
        let expression = try #require(WordTarget.expression(covering: drag, in: words, text: text))
        #expect(expression.parts.count == 8)
        #expect(expression.form == "red cats eat green apples while blue dogs")
    }

    @Test func oneWordIsNoExpression() {
        let text = "The backlog grew."
        #expect(WordTarget.expression(covering: range(of: "backlog", in: text), in: targets(text), text: text) == nil)
        #expect(WordTarget.expression(covering: NSRange(location: 0, length: 0), in: targets(text), text: text) == nil)
    }

    // Dragging over a phrasal's words gives the phrasal; over more, an expression with its verb.
    @Test func dragOverPhrasal() throws {
        let sentence = "I gave up smoking"
        let words = targets(sentence)
        let phrasal = try #require(words.first { $0.kind == .phrasal })
        #expect(WordTarget.expression(covering: range(of: "gave up", in: sentence), in: words, text: sentence) == phrasal)
        let longer = try #require(WordTarget.expression(covering: range(of: "gave up smoking", in: sentence), in: words, text: sentence))
        #expect(longer.kind == .expression)
        #expect(longer.title == "give up smoke")
        #expect(longer.dictionaryVerb == "give")
    }

    // Criterion 28, second example.
    @Test func savedPhrasalIsUnderlined() {
        let sentence = "I gave up"
        let words = targets(sentence)
        let marks = SavedWordMarks.ranges(of: words, savedKeys: ["give up"])
        #expect(text(sentence, marks) == ["gave up"])
        #expect(SavedWordMarks.ranges(of: words, savedKeys: ["give"]).map { text(sentence, [$0]) } == [["gave"]])
        #expect(SavedWordMarks.ranges(of: words, savedKeys: ["smoke"]).isEmpty)
    }

    // Criterion 31: the dictionary of an expression.
    @Test func phrasalDictionaryEntry() {
        let give = "give | ɡiv | verb 1 freely transfer. PHRASAL VERBS give away 1 (give something away) donate: I gave away all my books. give up 1 cease making an effort: he wasn't the kind to give up easily. 2 part with something. give up on (give up on someone) stop having faith. ORIGIN Old English giefan."
        #expect(PhrasalDictionary.entry(for: "give up", verb: "give", in: give) == "1 cease making an effort: he wasn't the kind to give up easily. 2 part with something.")
        #expect(PhrasalDictionary.entry(for: "give up on", verb: "give", in: give) == "(give up on someone) stop having faith.")
        #expect(PhrasalDictionary.entry(for: "give in", verb: "give", in: give) == nil)
        #expect(PhrasalDictionary.entry(for: "on the same page", verb: "give", in: give) == nil)
        #expect(PhrasalDictionary.entry(for: "give up", verb: "give", in: "give verb freely transfer.") == nil)
        let look = "look PHRASAL VERBS look in make a short visit: I will look in on you. look into | ˈlo͝ok into͞o | (look into something) investigate."
        #expect(PhrasalDictionary.entry(for: "look in", verb: "look", in: look) == "make a short visit: I will look in on you.")
        #expect(PhrasalDictionary.entry(for: "look into", verb: "look", in: look) == "| ˈlo͝ok into͞o | (look into something) investigate.")
    }
}
