import Capabilities
import Foundation
import NaturalLanguage

/// One clickable word of a text (criteria 1, 4, 5): where it is, what it is and its grouping key.
/// `WordTarget.all(in:language:)` reads a text once with `NLTagger`, so lemma and class come from the
/// word in its sentence. Ranges are UTF-16 (`NSRange`), the unit of the AppKit text views.
public struct WordTarget: Sendable, Hashable {
    /// Ranges of the word in the text, in reading order. One for a word; an expression whose words
    /// are apart ("look it up", phase 2a S4) has one per part.
    public let ranges: [NSRange]
    /// The form found in the text: "ran"; "look … up" for an expression in parts.
    public let form: String
    /// The card's title: the lemmas ("run", "look up"), or the form when there is no lemma (criterion 5).
    public let title: String
    /// `nil` when the language has no lemma (Japanese) or the tagger names no class P2 shows.
    public let partOfSpeech: PartOfSpeech?
    /// Door 2 (`GroupingKey`).
    public let key: String
    /// The sentence that contains the word (Q13: the context saved with it).
    public let sentenceRange: NSRange

    public init(
        ranges: [NSRange],
        form: String,
        title: String,
        partOfSpeech: PartOfSpeech?,
        key: String,
        sentenceRange: NSRange
    ) {
        self.ranges = ranges
        self.form = form
        self.title = title
        self.partOfSpeech = partOfSpeech
        self.key = key
        self.sentenceRange = sentenceRange
    }

    /// Whether the UTF-16 offset `location` falls on the word.
    public func contains(_ location: Int) -> Bool {
        ranges.contains { NSLocationInRange(location, $0) }
    }
}

/// Which column of a translation holds the study language (Must never "Palavra no idioma errado").
public enum TextSide: Sendable, Hashable {
    case source
    case target
}

extension WordTarget {
    /// The side of a text translated in `direction` whose words open the card: the one in the study
    /// language of the pair it was translated with (criteria 1, 4). `nil` when neither is (never
    /// happens with a pair's own directions).
    public static func clickableSide(of direction: TranslationDirection, study: Locale.Language) -> TextSide? {
        let study = LanguageTag.canonical(study)
        if LanguageTag.canonical(direction.source) == study { return .source }
        if LanguageTag.canonical(direction.target) == study { return .target }
        return nil
    }

    /// Every clickable word of `text`, a text in `language`, in reading order (criterion 1).
    /// Words are what `NLTagger` splits as words; numbers, punctuation and spaces never count, and a
    /// token needs at least one letter ("3.5", "42" are out).
    public static func all(in text: String, language: Locale.Language) -> [WordTarget] {
        guard !text.isEmpty else { return [] }
        let nlLanguage = nlLanguage(language)
        let schemes = NLTagger.availableTagSchemes(for: .word, language: nlLanguage)
        // Criterion 5: a language without lemmas (Japanese) shows the form, without a class.
        let hasLemma = schemes.contains(.lemma)
        let tagger = NLTagger(tagSchemes: hasLemma ? [.lexicalClass, .lemma] : [.tokenType])
        tagger.string = text
        let whole = text.startIndex..<text.endIndex
        tagger.setLanguage(nlLanguage, range: whole)
        let sentences = sentenceRanges(in: text, language: nlLanguage)

        var targets: [WordTarget] = []
        let options: NLTagger.Options = [.omitWhitespace, .omitPunctuation]
        tagger.enumerateTags(in: whole, unit: .word, scheme: hasLemma ? .lexicalClass : .tokenType, options: options) { tag, range in
            let form = String(text[range])
            guard tag != .number, form.unicodeScalars.contains(where: CharacterSet.letters.contains) else { return true }
            let lemma = hasLemma ? tagger.tag(at: range.lowerBound, unit: .word, scheme: .lemma).0?.rawValue : nil
            let nsRange = NSRange(range, in: text)
            let title = lemma.flatMap { $0.isEmpty ? nil : $0 } ?? form
            targets.append(WordTarget(
                ranges: [nsRange],
                form: form,
                title: title,
                partOfSpeech: hasLemma ? tag.flatMap(PartOfSpeech.init) : nil,
                key: GroupingKey.make([(lemma, form)]),
                sentenceRange: sentences.first { NSLocationInRange(nsRange.location, $0) } ?? NSRange(whole, in: text)
            ))
            return true
        }
        return targets
    }

    /// The target at the UTF-16 offset `location`, if any.
    public static func at(_ location: Int, in targets: [WordTarget]) -> WordTarget? {
        targets.first { $0.contains(location) }
    }

    /// The sentences of `text` as UTF-16 ranges, trailing spaces included as `NLTokenizer` gives them.
    static func sentenceRanges(in text: String, language: NLLanguage) -> [NSRange] {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        tokenizer.setLanguage(language)
        return tokenizer.tokens(for: text.startIndex..<text.endIndex).map { NSRange($0, in: text) }
    }

    /// `NLLanguage` uses the language code, and the script for Chinese ("zh-Hans").
    static func nlLanguage(_ language: Locale.Language) -> NLLanguage {
        let tag = LanguageTag.canonical(language)
        return NLLanguage(rawValue: tag.hasPrefix("zh") ? tag : (language.languageCode?.identifier ?? tag))
    }
}
