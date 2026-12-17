import Capabilities
import Foundation
import NaturalLanguage

/// `NLLanguageRecognizer` constrained to the two languages of the pair (phase 0: 18-20 of 20 right).
public struct DirectionDetector: DirectionDetecting {
    public init() {}

    public func direction(for text: String, in pair: LanguagePair) -> TranslationDirection? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let native = Self.nlLanguage(for: pair.native)
        let study = Self.nlLanguage(for: pair.study)
        let recognizer = NLLanguageRecognizer()
        recognizer.languageConstraints = [native, study]
        recognizer.processString(trimmed)

        // Only the two pair languages can come back; any other text (or no signal) falls
        // to the more likely of the two, with study → native as the tie-breaker.
        let hypotheses = recognizer.languageHypotheses(withMaximum: 2)
        let nativeScore = hypotheses[native] ?? 0
        let studyScore = hypotheses[study] ?? 0
        return nativeScore > studyScore ? pair.fromNative : pair.fromStudy
    }

    /// `Locale.Language` → `NLLanguage` (NLLanguage raw values are BCP-47 language codes,
    /// except Chinese, which carries the script).
    static func nlLanguage(for language: Locale.Language) -> NLLanguage {
        let code = language.languageCode?.identifier ?? language.minimalIdentifier
        if code == "zh" {
            return language.maximalIdentifier.contains("-Hant") ? .traditionalChinese : .simplifiedChinese
        }
        return NLLanguage(rawValue: code)
    }
}
