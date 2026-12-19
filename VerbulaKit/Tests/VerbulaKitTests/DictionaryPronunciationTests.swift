import Foundation
import Testing
@testable import Lexicon

@Suite("DictionaryPronunciation (2b criterion 8, AD-071)")
struct DictionaryPronunciationTests {
    static let english = Locale.Language(identifier: "en")
    static let spanish = Locale.Language(identifier: "es")
    static let portuguese = Locale.Language(identifier: "pt-BR")

    // The criterion's examples against this Mac's system dictionary.
    @Test func criterionExamplesWithTheSystemDictionary() {
        #expect(DictionaryPronunciation.pronunciation(of: "postpone", language: Self.english) == "/ˌpōs(t)ˈpōn/")
        #expect(DictionaryPronunciation.pronunciation(of: "backlog", language: Self.english) == "/ˈbakˌlôɡ/")
        #expect(DictionaryPronunciation.pronunciation(of: "run", language: Self.english) == "/rən/")
        // The dictionary returns the entry "figure": another headword.
        #expect(DictionaryPronunciation.pronunciation(of: "figure out", language: Self.english) == nil)
        // The Portuguese dictionary puts the hiatus note "e-u" between the bars: only ASCII.
        #expect(DictionaryPronunciation.pronunciation(of: "reunião", language: Self.portuguese) == nil)
        // No Spanish dictionary.
        #expect(DictionaryPronunciation.pronunciation(of: "aplazar", language: Self.spanish) == nil)
        // The English entry of a Spanish cognate fails the language check.
        #expect(DictionaryPronunciation.pronunciation(of: "hospital", language: Self.spanish) == nil)
    }

    // The same rules on fixed entries, independent of the dictionaries installed.
    @Test func firstPronunciationUpToTheComma() {
        let entry = "backlog back·log | ˈbakˌlôɡ, ˈbakˌläɡ | noun an accumulation of something, especially uncompleted work"
        #expect(DictionaryPronunciation.pronunciation(of: "backlog", language: Self.english) { _ in entry } == "/ˈbakˌlôɡ/")
    }

    @Test func headwordIgnoresCaseOnly() {
        let entry = "Postpone post·pone | ˌpōs(t)ˈpōn | verb cause or arrange for something to take place at a later time"
        #expect(DictionaryPronunciation.pronunciation(of: "postpone", language: Self.english) { _ in entry } == "/ˌpōs(t)ˈpōn/")
        #expect(DictionaryPronunciation.pronunciation(of: "postponed", language: Self.english) { _ in entry } == nil)
    }

    @Test func anotherHeadwordHasNoPronunciation() {
        let entry = "figure fig·ure | ˈfiɡyər | noun a number, especially one which forms part of official statistics"
        #expect(DictionaryPronunciation.pronunciation(of: "figure out", language: Self.english) { _ in entry } == nil)
        #expect(DictionaryPronunciation.pronunciation(of: "figure", language: Self.english) { _ in entry } == "/ˈfiɡyər/")
    }

    @Test func asciiOnlyOrMissingBarsHaveNoPronunciation() {
        let hiatus = "reunião | e-u | s. f. ato ou efeito de reunir-se; agrupamento de pessoas num mesmo local para tratar de algum assunto"
        #expect(DictionaryPronunciation.pronunciation(of: "reunião", language: Self.portuguese) { _ in hiatus } == nil)
        let noBars = "backlog noun an accumulation of something, especially uncompleted work or matters that need to be dealt with"
        #expect(DictionaryPronunciation.pronunciation(of: "backlog", language: Self.english) { _ in noBars } == nil)
        #expect(DictionaryPronunciation.pronunciation(of: "backlog", language: Self.english) { _ in nil } == nil)
    }

    @Test func entryInAnotherLanguageHasNoPronunciation() {
        let entry = "hospital hos·pi·tal | ˈhäˌspid(ə)l | noun an institution providing medical and surgical treatment and nursing care for sick or injured people"
        #expect(DictionaryPronunciation.pronunciation(of: "hospital", language: Self.spanish) { _ in entry } == nil)
        #expect(DictionaryPronunciation.pronunciation(of: "hospital", language: Self.english) { _ in entry } == "/ˈhäˌspid(ə)l/")
    }
}
