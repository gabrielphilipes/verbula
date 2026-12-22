import Capabilities
import Foundation

/// Where the source text of a translation came from.
public enum RecordOrigin: String, Sendable, CaseIterable {
    /// Typed or pasted in P1 (the only origin in phase 1a).
    case typed
    /// Selected text in another app (phase 1b).
    case selection
    /// Captured from the screen (phase 1b).
    case capture
    /// A word saved from a correction of the J3 (phase 3c, door 1, AD-138): never in the history.
    case writing
}

/// A translation that finished for the text that is in the P1 field right now.
public struct CompletedTranslation: Sendable, Hashable {
    public let sourceText: String
    public let translatedText: String
    public let direction: TranslationDirection

    public init(sourceText: String, translatedText: String, direction: TranslationDirection) {
        self.sourceText = sourceText
        self.translatedText = translatedText
        self.direction = direction
    }
}

/// Value copy of a `TranslationRecord`, used by the rules and the J4 views.
public struct HistoryEntry: Sendable, Hashable, Identifiable {
    public let id: UUID
    public let sourceText: String
    public let translatedText: String
    /// Canonical tag (`LanguageTag`) since 1c; BCP-47 (`en`, `pt-BR`) before.
    public let sourceLanguage: String
    /// Canonical tag (`LanguageTag`) since 1c; BCP-47 (`en`, `pt-BR`) before.
    public let targetLanguage: String
    /// Raw origin as stored; see `origin`.
    public let originRawValue: String
    public let sourceAppName: String?
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        sourceText: String,
        translatedText: String,
        sourceLanguage: String,
        targetLanguage: String,
        origin: RecordOrigin,
        sourceAppName: String? = nil,
        createdAt: Date
    ) {
        self.id = id
        self.sourceText = sourceText
        self.translatedText = translatedText
        self.sourceLanguage = sourceLanguage
        self.targetLanguage = targetLanguage
        self.originRawValue = origin.rawValue
        self.sourceAppName = sourceAppName
        self.createdAt = createdAt
    }

    public init(_ record: TranslationRecord) {
        id = record.id
        sourceText = record.sourceText
        translatedText = record.translatedText
        sourceLanguage = record.sourceLanguage
        targetLanguage = record.targetLanguage
        originRawValue = record.origin
        sourceAppName = record.sourceAppName
        createdAt = record.createdAt
    }

    /// Unknown raw values (written by a future version) read as `typed`.
    public var origin: RecordOrigin { RecordOrigin(rawValue: originRawValue) ?? .typed }

    public var direction: TranslationDirection {
        TranslationDirection(
            source: Locale.Language(identifier: sourceLanguage),
            target: Locale.Language(identifier: targetLanguage)
        )
    }
}
