import Capabilities
import Foundation
import Testing

@Suite("LanguagePair.phase1a (AD-010)")
struct LanguagePairTests {
    @Test func nativePortugueseStudiesEnglish() {
        let pair = LanguagePair.phase1a
        #expect(pair.native == Locale.Language(identifier: "pt-BR"))
        #expect(pair.study.languageCode == .english)
    }

    @Test func defaultDirectionIsEnglishToPortuguese() {
        let pair = LanguagePair.phase1a
        #expect(pair.fromStudy == TranslationDirection(source: Locale.Language(identifier: "en"), target: Locale.Language(identifier: "pt-BR")))
        #expect(pair.fromNative == TranslationDirection(source: pair.native, target: pair.study))
    }
}
