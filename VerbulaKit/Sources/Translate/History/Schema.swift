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

/// Door 1 of phase 1c (AD-049): adds `StudyLanguage`; `TranslationRecord` is the V1 class,
/// unchanged and without a relationship, so V1 → V2 is a lightweight migration with no backfill.
public enum SchemaV2: VersionedSchema {
    public static let versionIdentifier = Schema.Version(2, 0, 0)

    public static var models: [any PersistentModel.Type] { [SchemaV1.TranslationRecord.self, StudyLanguage.self] }

    /// One study language: a (native, study) pair of canonical tags (`LanguageTag`, door 2).
    /// Frozen once released: phase 2a defines `SchemaV3.StudyLanguage` with `words` (AD-063),
    /// otherwise V2 and V3 would share a checksum and opening the store would crash.
    @Model
    public final class StudyLanguage {
        #Unique<StudyLanguage>([\.nativeLanguage, \.studyLanguage])

        public var id: UUID
        /// Canonical tag, e.g. "pt-BR".
        public var nativeLanguage: String
        /// Canonical tag, e.g. "en".
        public var studyLanguage: String
        public var createdAt: Date
        /// Set by "Arquivar"/"−" (AD-053); a row is never deleted in phase 1c.
        public var archivedAt: Date?

        public init(
            id: UUID = UUID(),
            nativeLanguage: String,
            studyLanguage: String,
            createdAt: Date,
            archivedAt: Date? = nil
        ) {
            self.id = id
            self.nativeLanguage = nativeLanguage
            self.studyLanguage = studyLanguage
            self.createdAt = createdAt
            self.archivedAt = archivedAt
        }
    }
}

/// The current model versions.
public typealias TranslationRecord = SchemaV1.TranslationRecord
public typealias StudyLanguage = SchemaV2.StudyLanguage

/// The schema every container opens with.
public typealias CurrentSchema = SchemaV2

/// Door 2 (AD-003): every container is created through this plan. New schema versions are appended
/// to `schemas` with a migration stage; existing versions never change.
public enum VerbulaMigrationPlan: SchemaMigrationPlan {
    public static var schemas: [any VersionedSchema.Type] { [SchemaV1.self, SchemaV2.self] }
    public static var stages: [MigrationStage] {
        [.lightweight(fromVersion: SchemaV1.self, toVersion: SchemaV2.self)]
    }
}
