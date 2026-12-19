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

    /// "nesta frase: <sentido>" from the language model (criterion 12, AD-058); `nil` without it.
    public var senseInSentence: GeneratedText?
    /// "DICIONÁRIO": the cleaned first sense (criterion 13); `nil` hides the section.
    public var definition: String?
    /// "EXPLICAÇÃO" from the language model, arriving in streaming (criterion 14); `nil` hides the
    /// section, an empty text not yet complete is the section waiting for its first words.
    public var explanation: GeneratedText?

    public init(
        title: String,
        partOfSpeech: PartOfSpeech?,
        translation: String? = nil,
        senseInSentence: GeneratedText? = nil,
        definition: String? = nil,
        explanation: GeneratedText? = nil
    ) {
        self.title = title
        self.partOfSpeech = partOfSpeech
        self.translation = translation
        self.senseInSentence = senseInSentence
        self.definition = definition
        self.explanation = explanation
    }

    /// What the card shows under the isolated translation, in order (criteria 12-16): the
    /// "nesta frase" line once it has words, "DICIONÁRIO" and "EXPLICAÇÃO". The view draws only these.
    public var sections: [WordCardSection] {
        var sections: [WordCardSection] = []
        if let senseInSentence, !senseInSentence.text.isEmpty {
            sections.append(WordCardSection(.senseInSentence, generated: senseInSentence))
        }
        if let definition, !definition.isEmpty {
            sections.append(WordCardSection(dictionary: definition))
        }
        if let explanation, !(explanation.isComplete && explanation.text.isEmpty) {
            sections.append(WordCardSection(.explanation, generated: explanation))
        }
        return sections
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

/// Text written by the on-device language model. It only reaches the card inside a
/// `WordCardSection`, which always carries the "gerado no dispositivo" badge (Must never, criterion 16).
public struct GeneratedText: Sendable, Equatable {
    public var text: String
    /// The generation finished; until then the view shows the streaming state.
    public var isComplete: Bool

    public init(_ text: String, isComplete: Bool) {
        self.text = text
        self.isComplete = isComplete
    }
}

/// One part of P2 under the header. A section built from `GeneratedText` has
/// `showsGeneratedBadge == true` by construction; only the dictionary is built without it.
public struct WordCardSection: Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        /// "nesta frase: <sentido>", under the isolated translation.
        case senseInSentence
        /// "DICIONÁRIO".
        case dictionary
        /// "EXPLICAÇÃO".
        case explanation
    }

    public let kind: Kind
    public let text: String
    public let showsGeneratedBadge: Bool
    /// Model text still arriving.
    public let isStreaming: Bool

    init(dictionary text: String) {
        kind = .dictionary
        self.text = text
        showsGeneratedBadge = false
        isStreaming = false
    }

    init(_ kind: Kind, generated: GeneratedText) {
        self.kind = kind
        text = generated.text
        showsGeneratedBadge = true
        isStreaming = !generated.isComplete
    }
}
