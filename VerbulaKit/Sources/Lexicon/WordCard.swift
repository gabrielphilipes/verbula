import Foundation

/// What P2 shows for a lookup (Shape 3). S1 has the header: the lemma, the class and the isolated
/// translation. The dictionary, the "nesta frase" line and the explanation (S2) are added here as
/// sections, so the "gerado no dispositivo" badge is decided in one place (Must never).
public struct WordCard: Sendable, Equatable {
    /// The lemma, or the form without one (criterion 5).
    public var title: String
    public var partOfSpeech: PartOfSpeech?
    /// Isolated translation of the title by the system translator; `nil` until it arrives (criterion 6).
    public var translation: String?

    public init(title: String, partOfSpeech: PartOfSpeech?, translation: String? = nil) {
        self.title = title
        self.partOfSpeech = partOfSpeech
        self.translation = translation
    }

    /// Criterion 6: the translator capitalizes some single words ("figure out" → "Descobrir"); the
    /// translation starts in lowercase when the word does. Anything else is kept as it came, trimmed.
    public static func isolatedTranslation(_ translated: String, of word: String) -> String {
        let text = translated.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let wordFirst = word.first, wordFirst.isLowercase,
              let first = text.first, first.isUppercase
        else { return text }
        // "API" and other all-caps words keep their case.
        let firstWord = text.prefix { !$0.isWhitespace }
        if firstWord.count > 1, firstWord.allSatisfy({ !$0.isLetter || $0.isUppercase }) { return text }
        return first.lowercased() + text.dropFirst()
    }
}
