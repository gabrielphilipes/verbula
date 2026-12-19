import CoreServices
import Foundation
import NaturalLanguage

/// "DICIONÁRIO" of P2 (criterion 13, F4.3): the system dictionary's first sense of a word, cleaned,
/// and only when the entry is written in the study language. `DCSCopyTextDefinition` cannot pick the
/// dictionary ("saudade" comes from the English one) and returns plain text such as
/// "backlog back·log | ˈbakˌlôɡ | noun an accumulation of …: the company took…" (External behavior).
public enum DictionaryLookup {
    /// The cleaned first sense of `term` in `language`, or `nil` (no entry, an entry for another
    /// word, or an entry in another language): the section disappears without a message (F4.7).
    public static func definition(of term: String, language: Locale.Language) -> String? {
        guard let raw = systemEntry(of: term), isWritten(raw, in: language) else { return nil }
        return firstSense(of: raw, term: term)
    }

    /// The card's "DICIONÁRIO" for `target` (criteria 13, 31): a word's own entry; a phrasal's or an
    /// expression's entry in the "PHRASAL VERBS" section of its first verb (`dictionaryVerb`), whose
    /// entry must be written in `language` too. `nil` hides the section. `entry` reads the system
    /// dictionary; tests pass fixed entries.
    public static func definition(
        of target: WordTarget,
        language: Locale.Language,
        entry: (String) -> String? = systemEntry(of:)
    ) -> String? {
        switch target.kind {
        case .word:
            guard let raw = entry(target.title), isWritten(raw, in: language) else { return nil }
            return firstSense(of: raw, term: target.title)
        case .phrasal, .expression:
            guard let verb = target.dictionaryVerb, let raw = entry(verb) else { return nil }
            return phrasalSense(of: target.title, verb: verb, in: raw, language: language)
        }
    }

    /// Criterion 31: the first sense of `expression` ("give up") in the "PHRASAL VERBS" section of
    /// `raw`, the entry of `verb` ("give"), cleaned as a word's (criterion 13); `nil` when the entry
    /// is in another language or its section does not have the expression.
    public static func phrasalSense(of expression: String, verb: String, in raw: String, language: Locale.Language) -> String? {
        guard isWritten(raw, in: language) else { return nil }
        let text = raw.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        guard let body = PhrasalDictionary.entry(for: expression, verb: verb, in: text) else { return nil }
        // Before the sense: the pronunciation ("| ˈlo͝ok into͞o |") and the first sense number.
        let sense = body
            .replacingOccurrences(of: #"^\s*\|[^|]*\|"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"^\s*1(?:\.1)?(?=\s)"#, with: "", options: .regularExpression)
        return trimmed(sense)
    }

    /// The raw entry `DCSCopyTextDefinition` returns for `term`, if any.
    public static func systemEntry(of term: String) -> String? {
        let length = (term as NSString).length
        guard length > 0 else { return nil }
        return DCSCopyTextDefinition(nil, term as CFString, CFRange(location: 0, length: length))?
            .takeRetainedValue() as String?
    }

    /// Whether `NLLanguageRecognizer` reads the dictionary text as `language` (criterion 13).
    public static func isWritten(_ text: String, in language: Locale.Language) -> Bool {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(String(text.prefix(600)))
        guard let found = recognizer.dominantLanguage?.rawValue,
              let wanted = language.languageCode?.identifier
        else { return false }
        return Locale.Language(identifier: found).languageCode?.identifier == wanted
    }

    /// The first sense of a raw entry without the pronunciation, `|` separators, `<…>` and `[…]`
    /// marks, sense numbers and the example after ":" (criterion 13). `nil` when the entry is not
    /// about `term` (an expression gets the entry of its first word: "figure out" → "figure").
    public static func firstSense(of raw: String, term: String) -> String? {
        let text = raw.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        // The headword, then an optional homograph number ("better 1 bet·ter …").
        guard let headword = text.split(separator: " ").first,
              fold(String(headword)) == fold(term)
        else { return nil }
        var rest = String(text.dropFirst(headword.count))
        rest = rest.replacingOccurrences(of: #"^\s*\d+\b"#, with: "", options: .regularExpression)
        // Sections after the senses: ORIGIN, DERIVATIVES, PHRASAL VERBS, ETIMOLOGIA, LOCUÇÕES…
        if let section = rest.range(of: #"\b\p{Lu}{5,}(?!\p{Ll})"#, options: .regularExpression) {
            rest = String(rest[..<section.lowerBound])
        }
        // Before the first example, the pronunciations ("| ˈbakˌlôɡ |") go, then the header ends at
        // the first sense number or, in an entry without numbers, at its class.
        let beforeExample = rest.prefix { $0 != ":" && $0 != "•" && $0 != "<" }
        let header = String(beforeExample).replacingOccurrences(of: #"\|[^|]*\|"#, with: "", options: .regularExpression)
        rest = header + rest.dropFirst(beforeExample.count)
        guard let start = senseStart(in: header) else { return nil }
        return trimmed(String(rest[rest.index(rest.startIndex, offsetBy: start)...]))
    }

    /// A sense from its start: without the labels before it, the example and what follows it, and
    /// the `[…]`, `<…>` and `|` marks (criterion 13).
    private static func trimmed(_ start: String) -> String? {
        var sense = start
        // Labels before the sense: "(relies, relying)", "[no object]", "int.", "t. d.", "m.q.".
        sense = sense.replacingOccurrences(
            of: #"^(?:\s|\([^)]*\)|\[[^\]]*\]|[\p{L}.]{1,4}\.(?=\s))+"#, with: "", options: .regularExpression
        )
        // The sense ends at its example, a subsense, the next sense or an example separator.
        if let end = sense.range(of: #":|•|<|\s\|\s|\s\d+(?:\.\d+)?\s"#, options: .regularExpression) {
            sense = String(sense[..<end.lowerBound])
        }
        sense = sense.replacingOccurrences(of: #"\[[^\]]*\]|<[^>]*>|\|"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: ".,;")))
        return sense.isEmpty ? nil : sense
    }

    /// Offset (in characters) where the first sense starts inside `header`.
    private static func senseStart(in header: String) -> Int? {
        if let number = header.range(of: #"(?:^|(?<=\s))1(?=\s)"#, options: .regularExpression) {
            return header.distance(from: header.startIndex, to: number.upperBound)
        }
        if let partOfSpeech = header.range(of: classPattern, options: .regularExpression) {
            return header.distance(from: header.startIndex, to: partOfSpeech.upperBound)
        }
        return nil
    }

    /// Classes of the English dictionary, whose short entries have no sense numbers.
    private static let classPattern = #"\b(?:noun|verb|adjective|adverb|pronoun|preposition|conjunction|exclamation|determiner|predeterminer|abbreviation|prefix|suffix|number|symbol|contraction)\b"#

    private static func fold(_ word: String) -> String {
        word.replacingOccurrences(of: "·", with: "")
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }
}
