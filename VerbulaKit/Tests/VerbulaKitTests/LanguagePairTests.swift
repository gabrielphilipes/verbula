import Capabilities
import Foundation
import Testing

@Suite("LanguagePair directions")
struct LanguagePairTests {
    @Test func directionsOfThePair() {
        let pair = LanguagePair(native: Locale.Language(identifier: "pt"), study: Locale.Language(identifier: "en"))
        #expect(pair.fromStudy == TranslationDirection(source: pair.study, target: pair.native))
        #expect(pair.fromNative == TranslationDirection(source: pair.native, target: pair.study))
    }
}
