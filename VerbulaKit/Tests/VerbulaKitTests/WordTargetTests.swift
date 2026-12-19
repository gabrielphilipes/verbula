import Capabilities
import Foundation
import Testing
@testable import Lexicon

@Suite("Clickable words, lemma, class and grouping key (2a criteria 1, 4, 5; door 2)")
struct WordTargetTests {
    static let english = Locale.Language(identifier: "en")
    static let portuguese = Locale.Language(identifier: "pt-BR")
    static let japanese = Locale.Language(identifier: "ja")

    private func forms(_ text: String, _ language: Locale.Language = english) -> [String] {
        WordTarget.all(in: text, language: language).map(\.form)
    }

    private func target(_ form: String, in text: String, _ language: Locale.Language = english) throws -> WordTarget {
        try #require(WordTarget.all(in: text, language: language).first { $0.form == form })
    }

    // Criterion 1: numbers, punctuation and spaces are never clickable.
    @Test func numbersPunctuationAndSpacesAreNotWords() {
        #expect(forms("It costs 42 dollars, and 3.5 cents!") == ["It", "costs", "dollars", "and", "cents"])
        #expect(forms("   ").isEmpty)
        #expect(forms("").isEmpty)
    }

    @Test func rangesPointAtTheWordInUTF16() throws {
        let text = "Reunião às 10h — backlog"
        let word = try target("backlog", in: text)
        #expect((text as NSString).substring(with: word.ranges[0]) == "backlog")
        #expect(word.contains(word.ranges[0].location))
        #expect(!word.contains(word.ranges[0].location - 1))
        #expect(WordTarget.at(word.ranges[0].location + 3, in: WordTarget.all(in: text, language: Self.english)) == word)
    }

    // Criteria 1 and 4: only the side in the study language of the pair opens the card.
    @Test func clickableSideIsTheStudyLanguage() {
        let pair = LanguagePair(native: Self.portuguese, study: Self.english)
        #expect(WordTarget.clickableSide(of: pair.fromStudy, study: pair.study) == .source)
        // Português → Inglês: "reunião" (source) does not open a card; "meeting" (target) does.
        #expect(WordTarget.clickableSide(of: pair.fromNative, study: pair.study) == .target)
        // The system variants of the pair ("pt" for "pt-BR", "en-US") are the same languages.
        let variants = TranslationDirection(source: Locale.Language(identifier: "pt"), target: Locale.Language(identifier: "en-US"))
        #expect(WordTarget.clickableSide(of: variants, study: Self.english) == .target)
        let other = TranslationDirection(source: Locale.Language(identifier: "es"), target: Self.portuguese)
        #expect(WordTarget.clickableSide(of: other, study: Self.english) == nil)
    }

    // Criterion 5
    @Test func lemmaAndClass() throws {
        let ran = try target("ran", in: "She ran home.")
        #expect(ran.title == "run")
        #expect(ran.partOfSpeech == .verb)
        let children = try target("children", in: "The children were tired.")
        #expect(children.title == "child")
        #expect(children.partOfSpeech == .noun)
        // The tagger does not give "good".
        #expect(try target("better", in: "This is better.").title == "better")
    }

    @Test func languageWithoutLemmaShowsTheFormWithoutClass() {
        let words = WordTarget.all(in: "私は本を読みます", language: Self.japanese)
        #expect(!words.isEmpty)
        #expect(words.allSatisfy { $0.partOfSpeech == nil && $0.title == $0.form })
    }

    @Test func portugueseHasLemmas() throws {
        let word = try target("crianças", in: "As crianças correram.", Self.portuguese)
        #expect(word.title == "criança")
        #expect(word.partOfSpeech == .noun)
    }

    // Criterion 8 example: the sentence is the one with the word.
    @Test func sentenceOfTheWord() throws {
        let text = "First one here. Second has backlog! Third one."
        let word = try target("backlog", in: text)
        let lookup = try #require(WordLookup(
            target: word, in: text,
            pair: LanguagePair(native: Self.portuguese, study: Self.english),
            studyLanguageID: UUID(), source: .typed, date: .now
        ))
        #expect(lookup.sentence == "Second has backlog!")
        #expect(lookup.formRange == [11, 7])
        #expect((lookup.sentence as NSString).substring(with: NSRange(location: 11, length: 7)) == "backlog")
    }

    @Test func lookupOfAChangedTextIsNil() throws {
        let word = try target("backlog", in: "Second has backlog!")
        #expect(WordLookup(
            target: word, in: "short", pair: LanguagePair(native: Self.portuguese, study: Self.english),
            studyLanguageID: UUID(), source: .typed, date: .now
        ) == nil)
    }

    // Door 2
    @Test func groupingKey() throws {
        #expect(try target("ran", in: "She ran home.").key == "run")
        #expect(try target("Run", in: "Run home now.").key == "run")
        #expect(try target("Backlog", in: "Backlog grew.").key == "backlog")
        #expect(GroupingKey.make([("give", "gave"), ("up", "up")]) == "give up")
        // Without a lemma: the form in lowercase, without width differences.
        #expect(GroupingKey.part(lemma: nil, form: "ＡＢＣ") == "abc")
        #expect(GroupingKey.part(lemma: "", form: "Tokyo") == "tokyo")
        #expect(GroupingKey.part(lemma: nil, form: "本") == "本")
        // The class is not in the key.
        #expect(GroupingKey.make([("run", "run")]) == "run")
    }
}
