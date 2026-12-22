import Foundation
import Lexicon

/// Criteria 29, 30 (F7.4, Q7, Q7b, AD-140): which correction offers "Salvar “<palavra>”" and what is
/// saved. The button appears when the replacement brings exactly one word that is not written in
/// the original span (ignoring case) and whose `GroupingKey` is not saved in the language yet.
public enum WritingSave {
    /// The one new word of `replacement` and its UTF-16 range in `replacement`; `nil` when there is
    /// none or more than one.
    public static func newWord(original: String, replacement: String, language: Locale.Language) -> (word: String, range: NSRange)? {
        let written = Set(WritingDiff.words(in: original, language: language).map { $0.text.lowercased() })
        let new = WritingDiff.words(in: replacement, language: language).filter { !written.contains($0.text.lowercased()) }
        guard new.count == 1, let word = new.first else { return nil }
        return (word.text, word.range)
    }

    /// Criterion 30: the paragraph with `change` applied (the corrected sentence) and the
    /// `WordTarget` of its new word there, whose lemma and key are saved.
    public static func target(for change: TextChange, in paragraph: String, language: Locale.Language) -> (text: String, target: WordTarget)? {
        guard let new = newWord(original: change.original, replacement: change.replacement, language: language),
              NSMaxRange(change.range) <= (paragraph as NSString).length
        else { return nil }
        let corrected = (paragraph as NSString).replacingCharacters(in: change.range, with: change.replacement)
        let location = change.range.location + new.range.location
        let targets = WordTarget.all(in: corrected, language: language)
        guard let target = WordTarget.at(location, in: targets) else { return nil }
        return (corrected, target)
    }
}

/// What "Salvar" of one correction offers (criterion 29).
public struct NewWord: Sendable, Equatable {
    /// As written in the correction ("by").
    public let word: String
    /// `GroupingKey` of the word in the corrected sentence.
    public let key: String
}
