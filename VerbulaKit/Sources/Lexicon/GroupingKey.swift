import Foundation

/// Door 2 of phase 2a (AD-063): the key a `WordEntry` is unique by inside its study language.
/// The lemmas in lowercase joined by " " ("ran" → `run`, "gave … up" → `give up`); a word without a
/// lemma (a language without lemmas, such as Japanese, or a word the tagger has no lemma for) counts
/// with its form in lowercase and without width differences. The word class is not part of the key
/// (Q7). Never change this rule: saved keys are written once and compared with it (AD-067).
public enum GroupingKey {
    /// One part of the key: the lemma of a word, or its form when the lemma is `nil` or empty.
    public static func part(lemma: String?, form: String) -> String {
        if let lemma, !lemma.isEmpty {
            return lemma.lowercased()
        }
        return form.lowercased().folding(options: [.caseInsensitive, .widthInsensitive], locale: nil)
    }

    /// The key of a word or expression, from its words in reading order.
    public static func make(_ words: [(lemma: String?, form: String)]) -> String {
        words.map { part(lemma: $0.lemma, form: $0.form) }.joined(separator: " ")
    }
}
