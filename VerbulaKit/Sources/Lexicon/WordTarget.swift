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
    /// A word, a phrasal verb joined by `all(in:language:)` (criterion 29) or an expression dragged
    /// over or ⇧-clicked (criterion 31).
    public let kind: Kind
    /// The single words a phrasal or an expression is made of, in reading order: the verb and the
    /// particle of a phrasal ("Ver só “give”", criterion 30). Empty for a word.
    public let parts: [WordTarget]

    public enum Kind: Sendable, Hashable {
        case word
        case phrasal
        case expression
    }

    public init(
        ranges: [NSRange],
        form: String,
        title: String,
        partOfSpeech: PartOfSpeech?,
        key: String,
        sentenceRange: NSRange,
        kind: Kind = .word,
        parts: [WordTarget] = []
    ) {
        self.ranges = ranges
        self.form = form
        self.title = title
        self.partOfSpeech = partOfSpeech
        self.key = key
        self.sentenceRange = sentenceRange
        self.kind = kind
        self.parts = parts
    }

    /// The verb of a phrasal, the word "Ver só" switches the card to (criterion 30).
    public var phrasalVerb: WordTarget? {
        kind == .phrasal ? parts.first : nil
    }

    /// The lemma of the first verb of a phrasal or an expression, whose dictionary entry has the
    /// "PHRASAL VERBS" section (criterion 31, `PhrasalDictionary`). `nil` for a word or without a verb.
    public var dictionaryVerb: String? {
        parts.first { $0.partOfSpeech == .verb }?.title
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

        var words: [WordTarget] = []
        var particles: Set<Int> = []
        let options: NLTagger.Options = [.omitWhitespace, .omitPunctuation]
        tagger.enumerateTags(in: whole, unit: .word, scheme: hasLemma ? .lexicalClass : .tokenType, options: options) { tag, range in
            let form = String(text[range])
            guard tag != .number, form.unicodeScalars.contains(where: CharacterSet.letters.contains) else { return true }
            let lemma = hasLemma ? tagger.tag(at: range.lowerBound, unit: .word, scheme: .lemma).0?.rawValue : nil
            let nsRange = NSRange(range, in: text)
            let title = lemma.flatMap { $0.isEmpty ? nil : $0 } ?? form
            if tag == .particle { particles.insert(words.count) }
            words.append(WordTarget(
                ranges: [nsRange],
                form: form,
                title: title,
                partOfSpeech: hasLemma ? tag.flatMap(PartOfSpeech.init) : nil,
                key: GroupingKey.make([(lemma, form)]),
                sentenceRange: sentences.first { NSLocationInRange(nsRange.location, $0) } ?? NSRange(whole, in: text)
            ))
            return true
        }
        guard language.languageCode == .english else { return words }
        return joiningPhrasalVerbs(words, particles: particles, in: text)
    }

    /// Criterion 29 (AD-059): in English a verb followed by a `Particle`, right after it or with one
    /// pronoun between ("look it up"), is one target; "to" never is a particle here ("need to").
    /// The pronoun stays a word of its own. Words without a class ("figure it out": "figure" is a
    /// noun or "out" a preposition) stay apart.
    static func joiningPhrasalVerbs(_ words: [WordTarget], particles: Set<Int>, in text: String) -> [WordTarget] {
        var result: [WordTarget] = []
        var joined: Set<Int> = []
        for (index, word) in words.enumerated() where !joined.contains(index) {
            guard word.partOfSpeech == .verb else { result.append(word); continue }
            let candidates = [index + 1, index + 2].filter { $0 < words.count }
            let particle = candidates.first { candidate in
                guard particles.contains(candidate),
                      words[candidate].form.lowercased() != "to",
                      words[candidate].sentenceRange == word.sentenceRange
                else { return false }
                // One pronoun between at most.
                return candidate == index + 1 || words[index + 1].partOfSpeech == .pronoun
            }
            guard let particle else { result.append(word); continue }
            joined.insert(particle)
            result.append(joining([word, words[particle]], kind: .phrasal, partOfSpeech: .verb, in: text))
        }
        return result.sorted { $0.ranges[0].location < $1.ranges[0].location }
    }

    /// One target made of `words` (in reading order): one range when nothing but spaces separate
    /// them ("gave up"), one per word otherwise ("look … up"). The title and key join the lemmas.
    static func joining(_ words: [WordTarget], kind: Kind, partOfSpeech: PartOfSpeech?, in text: String) -> WordTarget {
        let utf16 = text as NSString
        let first = words[0].ranges[0], last = words[words.count - 1].ranges[0]
        let span = NSRange(location: first.location, length: NSMaxRange(last) - first.location)
        let ranges: [NSRange]
        let form: String
        if kind == .expression || zip(words, words.dropFirst()).allSatisfy({ previous, next in
            let gap = NSRange(location: NSMaxRange(previous.ranges[0]), length: next.ranges[0].location - NSMaxRange(previous.ranges[0]))
            return utf16.substring(with: gap).allSatisfy(\.isWhitespace)
        }) {
            ranges = [span]
            form = utf16.substring(with: span)
        } else {
            ranges = words.map { $0.ranges[0] }
            form = words.map(\.form).joined(separator: " … ")
        }
        return WordTarget(
            ranges: ranges,
            form: form,
            title: words.map(\.title).joined(separator: " "),
            partOfSpeech: partOfSpeech,
            key: words.map(\.key).joined(separator: " "),
            sentenceRange: words[0].sentenceRange,
            kind: kind,
            parts: words
        )
    }

    /// Criterion 31: the expression of the clickable words `selection` touches (a drag, or a click
    /// and a ⇧-click), cut to the sentence of the first word and to its first `maxExpressionWords`
    /// words; title and key are the lemmas joined, without a class. `nil` under two words. A
    /// selection of exactly a phrasal's words gives the phrasal back.
    public static func expression(covering selection: NSRange, in targets: [WordTarget], text: String) -> WordTarget? {
        let words = targets
            .flatMap { $0.kind == .word ? [$0] : $0.parts }
            .filter { word in word.ranges.contains { NSIntersectionRange($0, selection).length > 0 } }
            .sorted { $0.ranges[0].location < $1.ranges[0].location }
        guard let first = words.first else { return nil }
        let inSentence = Array(words.filter { $0.sentenceRange == first.sentenceRange }.prefix(maxExpressionWords))
        guard inSentence.count >= 2 else { return nil }
        if let phrasal = targets.first(where: { $0.kind == .phrasal && $0.parts == inSentence }) {
            return phrasal
        }
        return joining(inSentence, kind: .expression, partOfSpeech: nil, in: text)
    }

    /// Criterion 31: an expression has at most eight words.
    public static let maxExpressionWords = 8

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
