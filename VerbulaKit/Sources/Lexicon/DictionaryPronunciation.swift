import Foundation

/// The pronunciation of the J2 detail (2b criterion 8, AD-071): the system dictionary's own notation
/// (not IPA), between slashes. `DCSCopyTextDefinition` returns plain text such as
/// "postpone post·pone | ˌpōs(t)ˈpōn | verb …" or "backlog back·log | ˈbakˌlôɡ, ˈbakˌläɡ | noun …".
public enum DictionaryPronunciation {
    /// "/ˌpōs(t)ˈpōn/" for "postpone" in English, or `nil` (the line disappears without a message).
    /// `entry` reads the system dictionary; tests pass fixed entries.
    public static func pronunciation(
        of lemma: String,
        language: Locale.Language,
        entry: (String) -> String? = DictionaryLookup.systemEntry(of:)
    ) -> String? {
        let term = lemma.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty, let raw = entry(term) else { return nil }
        return pronunciation(inEntry: raw, lemma: term, language: language)
    }

    /// The first pronunciation between the first pair of vertical bars of `raw` (up to its first
    /// comma), between slashes, only when:
    /// - the entry is written in `language`, the same check as the 2a definition (the dictionary
    ///   returns the English entry for cognates such as "hospital" studied in Spanish);
    /// - its headword is `lemma`, ignoring case and the "·" syllable marks ("figure out" gets the
    ///   entry "figure");
    /// - the text has a character outside ASCII (the Portuguese dictionary puts hiatus notes such as
    ///   "e-u" between the bars).
    public static func pronunciation(inEntry raw: String, lemma: String, language: Locale.Language) -> String? {
        guard DictionaryLookup.isWritten(raw, in: language) else { return nil }
        let text = raw.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        guard let headword = text.split(separator: " ").first,
              fold(String(headword)) == fold(lemma.trimmingCharacters(in: .whitespacesAndNewlines))
        else { return nil }
        guard let bars = text.range(of: #"\|[^|]*\|"#, options: .regularExpression) else { return nil }
        let inside = text[bars].dropFirst().dropLast()
        let first = (inside.split(separator: ",", omittingEmptySubsequences: false).first ?? inside)
            .trimmingCharacters(in: .whitespaces)
        guard !first.isEmpty, first.unicodeScalars.contains(where: { !$0.isASCII }) else { return nil }
        return "/\(first)/"
    }

    private static func fold(_ word: String) -> String {
        word.replacingOccurrences(of: "·", with: "").lowercased()
    }
}
