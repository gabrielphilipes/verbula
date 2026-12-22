import Capabilities
import Foundation
import NaturalLanguage

/// Criteria 11, 12 (Must never: "Traduzir em vez de corrigir"): whether a paragraph is written in
/// the study language. `NLLanguageRecognizer` constrained to the pair, as `DirectionDetector`; only
/// a paragraph of 4 words or more with the native language ahead counts as another language, so a
/// greeting ("Hi Sarah,") or a name ("Gabriel") stays in the study language.
public enum ParagraphLanguage {
    public static let minimumWords = 4

    @Sendable
    public static func isStudyLanguage(_ text: String, pair: LanguagePair) -> Bool {
        let words = WritingDiff.words(in: text, language: pair.study)
        guard words.count >= minimumWords else { return true }
        let native = WritingDiff.nlLanguage(for: pair.native)
        let study = WritingDiff.nlLanguage(for: pair.study)
        let recognizer = NLLanguageRecognizer()
        recognizer.languageConstraints = [native, study]
        recognizer.processString(text)
        let hypotheses = recognizer.languageHypotheses(withMaximum: 2)
        return (hypotheses[native] ?? 0) <= (hypotheses[study] ?? 0)
    }
}
