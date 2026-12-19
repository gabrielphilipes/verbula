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
        let length = (term as NSString).length
        guard length > 0,
              let raw = DCSCopyTextDefinition(nil, term as CFString, CFRange(location: 0, length: length))?
                .takeRetainedValue() as String?,
              isWritten(raw, in: language)
        else { return nil }
        return firstSense(of: raw, term: term)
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
        var sense = String(rest[rest.index(rest.startIndex, offsetBy: start)...])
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
