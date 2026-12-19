import Foundation

/// The draft of "Editar" in the J2 (`j2-editar`, 2b criteria 19-27): what the fields hold and the
/// contexts marked for removal. Nothing reaches the store until `Vocabulary.apply` ("Salvar");
/// dropping the draft ("Cancelar", Esc, another active language) changes nothing.
public struct WordEdit: Sendable, Equatable {
    /// The word as it was when "Editar" opened.
    public let original: VocabularyWord
    /// "Palavra (forma de dicionário)". Only what shows: the key never changes (door 2, AD-067).
    public var lemma: String
    /// "Classe"; `nil` = "Sem classe" (criterion 20, AD-094).
    public var wordClass: VocabularyClass?
    /// "Tradução".
    public var translation: String
    /// "Explicação": the stored text, or empty when there is none (`nil` or `""`).
    public var explanation: String
    /// The contexts struck through by their trash (criterion 25, AD-072).
    public private(set) var removedContextIDs: Set<UUID> = []

    public init(_ word: VocabularyWord) {
        original = word
        lemma = word.lemma
        wordClass = word.wordClass
        translation = word.translation
        explanation = word.explanation ?? ""
    }

    public var wordID: UUID { original.id }

    /// Criterion 22: the lemma and the translation are written without spaces at the ends.
    public var trimmedLemma: String { lemma.trimmingCharacters(in: .whitespacesAndNewlines) }
    public var trimmedTranslation: String { translation.trimmingCharacters(in: .whitespacesAndNewlines) }
    /// Criterion 23: an explanation emptied by the author is written as `""`.
    public var trimmedExplanation: String { explanation.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Criterion 21: "Salvar" is disabled while the lemma or the translation is empty (spaces count
    /// as empty).
    public var canSave: Bool { !trimmedLemma.isEmpty && !trimmedTranslation.isEmpty }

    /// Criterion 24: the explanation is written only when the field differs from what it held when
    /// "Editar" opened, so an explanation generated meanwhile is not overwritten by the old text.
    public var explanationChanged: Bool { explanation != (original.explanation ?? "") }

    /// The class is written only when the author picked another one, so the value a 2a save stored
    /// stays as it was (AD-102).
    public var classChanged: Bool { wordClass != original.wordClass }

    public func isRemoved(_ contextID: UUID) -> Bool { removedContextIDs.contains(contextID) }

    /// Criterion 25: the trash of the only context left unmarked is disabled; a marked context can
    /// always be unmarked.
    public func canToggleRemoval(of contextID: UUID) -> Bool {
        guard original.contexts.contains(where: { $0.id == contextID }) else { return false }
        return isRemoved(contextID) || keptContextCount > 1
    }

    /// The trash of a context: marks it, or unmarks it when it is already marked (criterion 25).
    public mutating func toggleRemoval(of contextID: UUID) {
        guard canToggleRemoval(of: contextID) else { return }
        if isRemoved(contextID) {
            removedContextIDs.remove(contextID)
        } else {
            removedContextIDs.insert(contextID)
        }
    }

    /// The contexts that stay after "Salvar".
    public var keptContextCount: Int {
        original.contexts.count { !removedContextIDs.contains($0.id) }
    }
}
