import Capabilities
import Foundation
import Testing
@testable import Lexicon
@testable import Translate

@Suite("O6 sentences (criterion 45)")
struct FirstTranslationTests {
    static let expected: [(tag: String, sentence: String, word: String)] = [
        ("en", "The meeting was postponed until further notice.", "postponed"),
        ("es", "La reunión se aplazó hasta nuevo aviso.", "aplazó"),
        ("fr", "La réunion a été reportée jusqu'à nouvel ordre.", "reportée"),
        ("de", "Wir müssen das Treffen verschieben.", "verschieben"),
        ("it", "Dobbiamo rinviare la riunione.", "rinviare"),
        ("pt-BR", "A reunião foi adiada até segunda ordem.", "adiada"),
        ("pt-PT", "A reunião foi adiada até segunda ordem.", "adiada"),
    ]

    @Test(arguments: expected.map(\.tag))
    func eachStudyLanguageHasItsSentence(tag: String) throws {
        let row = try #require(Self.expected.first { $0.tag == tag })
        let first = try #require(FirstTranslation.sentence(forStudy: tag))
        #expect(first.sentence == row.sentence)
        #expect(first.word == row.word)
        #expect((first.sentence as NSString).substring(with: first.wordRange) == row.word)
        #expect(FirstTranslation.isShown(studyTag: tag))
    }

    @Test func otherLanguagesHaveNoO6() {
        for tag in ["ja", "ko", "zh-Hans", "ru", "nl", "ar", nil] as [String?] {
            #expect(FirstTranslation.sentence(forStudy: tag) == nil)
            #expect(!FirstTranslation.isShown(studyTag: tag))
        }
    }

    @Test func storedFormsOfTheTagFindTheSentence() {
        #expect(FirstTranslation.sentence(forStudy: "en-US")?.word == "postponed")
        #expect(FirstTranslation.sentence(forStudy: "pt")?.word == "adiada")
        #expect(FirstTranslation.sentence(forStudy: "pt_PT")?.word == "adiada")
    }

    // Q15
    @Test func onlyAnAvailableTranslationKeepsO6() {
        #expect(FirstTranslation.isShown(studyTag: "en", translation: .available))
        #expect(!FirstTranslation.isShown(studyTag: "en", translation: .needsDownload))
        #expect(!FirstTranslation.isShown(studyTag: "en", translation: .unavailable))
        #expect(!FirstTranslation.isShown(studyTag: "en", translation: .unavailableOnThisMac))
        #expect(!FirstTranslation.isShown(studyTag: "ja", translation: .available))
    }

    /// Criterion 48: the highlighted word is a clickable word of its sentence on this macOS, so its
    /// card opens with the P2 rules (lemma, class).
    @Test(arguments: expected.map(\.tag))
    func highlightedWordIsAWordTargetOfItsSentence(tag: String) throws {
        let first = try #require(FirstTranslation.sentence(forStudy: tag))
        let targets = WordTarget.all(in: first.sentence, language: Locale.Language(identifier: tag))
        let target = try #require(WordTarget.at(first.wordRange.location, in: targets))
        #expect(target.ranges == [first.wordRange])
        #expect(target.form == first.word)
    }
}
