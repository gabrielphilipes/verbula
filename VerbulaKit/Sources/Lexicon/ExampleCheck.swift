import Capabilities
import Foundation
import NaturalLanguage

/// Criterion 14 (review F1): an example of the explanation is kept only when it is written in the
/// study language and contains the word, in any of its forms. The model often writes the examples
/// in the native language, or without the word; those are dropped before the card shows them.
public enum ExampleCheck {
    /// The examples of `examples` that pass `accepts`, in order.
    public static func accepted(_ examples: [String], for target: WordTarget, pair: LanguagePair) -> [String] {
        examples.filter { accepts($0, for: target, pair: pair) }
    }

    /// `example` is in the study language (not the native one) and contains the word of `target`.
    public static func accepts(_ example: String, for target: WordTarget, pair: LanguagePair) -> Bool {
        isInStudyLanguage(example, pair: pair) && contains(example, target: target, language: pair.study)
    }

    /// Between the pair's two languages, `NLLanguageRecognizer` finds the study language the more
    /// likely one.
    static func isInStudyLanguage(_ text: String, pair: LanguagePair) -> Bool {
        let study = nlLanguage(pair.study)
        let native = nlLanguage(pair.native)
        let recognizer = NLLanguageRecognizer()
        if study != native { recognizer.languageConstraints = [study, native] }
        recognizer.processString(text)
        return recognizer.dominantLanguage == study
    }

    /// Every part of the word (each word of a phrasal or expression, in reading order) appears in
    /// `text` as its form, its title or a word whose lemma is that part of the key ("backlogs",
    /// "gave … up").
    static func contains(_ text: String, target: WordTarget, language: Locale.Language) -> Bool {
        let keyParts = target.key.split(separator: " ").map(String.init)
        let formParts = words(of: target.form)
        let titleParts = words(of: target.title)
        let wanted: [Set<String>] = keyParts.indices.map { index in
            var options: Set<String> = [fold(keyParts[index])]
            if formParts.count == keyParts.count { options.insert(fold(formParts[index])) }
            if titleParts.count == keyParts.count { options.insert(fold(titleParts[index])) }
            return options
        }
        guard !wanted.isEmpty else { return false }
        var next = 0
        for token in tokens(of: text, language: language) where wanted[next].contains(token.form) || token.lemma.map(wanted[next].contains) == true {
            next += 1
            if next == wanted.count { return true }
        }
        return false
    }

    private static func tokens(of text: String, language: Locale.Language) -> [(form: String, lemma: String?)] {
        let tagger = NLTagger(tagSchemes: [.lemma])
        tagger.string = text
        tagger.setLanguage(nlLanguage(language), range: text.startIndex..<text.endIndex)
        var result: [(String, String?)] = []
        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .lemma,
                             options: [.omitWhitespace, .omitPunctuation]) { tag, range in
            let lemma = tag?.rawValue
            result.append((fold(String(text[range])), lemma.flatMap { $0.isEmpty ? nil : fold($0) }))
            return true
        }
        return result
    }

    private static func words(of text: String) -> [String] {
        text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .widthInsensitive], locale: nil)
    }

    private static func nlLanguage(_ language: Locale.Language) -> NLLanguage {
        let tag = LanguageTag.canonical(language)
        if tag.hasPrefix("zh") { return NLLanguage(rawValue: tag) }
        return NLLanguage(rawValue: language.languageCode?.identifier ?? tag)
    }
}
