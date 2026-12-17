import Foundation
import SwiftData

/// Door 2 (AD-003): the first SwiftData schema of the app, versioned from day one so that a later
/// schema change migrates the history instead of dropping it ("Losing the history").
public enum SchemaV1: VersionedSchema {
    public static let versionIdentifier = Schema.Version(1, 0, 0)

    public static var models: [any PersistentModel.Type] { [TranslationRecord.self] }

    /// One finished translation kept in the history (J4).
    @Model
    public final class TranslationRecord {
        public var id: UUID
        public var sourceText: String
        public var translatedText: String
        /// BCP-47, e.g. "en", "pt-BR".
        public var sourceLanguage: String
        /// BCP-47, e.g. "en", "pt-BR".
        public var targetLanguage: String
        /// `typed`, `selection` or `capture` (see `RecordOrigin`).
        public var origin: String
        /// App the text came from (selection, 1b); `nil` for typed text.
        public var sourceAppName: String?
        public var createdAt: Date

        public init(
            id: UUID = UUID(),
            sourceText: String,
            translatedText: String,
            sourceLanguage: String,
            targetLanguage: String,
            origin: String,
            sourceAppName: String?,
            createdAt: Date
        ) {
            self.id = id
            self.sourceText = sourceText
            self.translatedText = translatedText
            self.sourceLanguage = sourceLanguage
            self.targetLanguage = targetLanguage
            self.origin = origin
            self.sourceAppName = sourceAppName
            self.createdAt = createdAt
        }
    }
}

/// The current model version.
public typealias TranslationRecord = SchemaV1.TranslationRecord

/// Door 2 (AD-003): every container is created through this plan. New schema versions are appended
/// to `schemas` with a migration stage; existing versions never change.
public enum VerbulaMigrationPlan: SchemaMigrationPlan {
    public static var schemas: [any VersionedSchema.Type] { [SchemaV1.self] }
    public static var stages: [MigrationStage] { [] }
}
