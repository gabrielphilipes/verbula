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

/// Door 1 of phase 2a (AD-063): adds the vocabulary. `WordEntry` and `Occurrence` are new and
/// `StudyLanguage` gains `words`; V2's class stays frozen, so the two versions have different
/// checksums. V2 → V3 is a lightweight migration with nothing to fill (the vocabulary starts empty).
public enum SchemaV3: VersionedSchema {
    public static let versionIdentifier = Schema.Version(3, 0, 0)

    public static var models: [any PersistentModel.Type] {
        [SchemaV1.TranslationRecord.self, StudyLanguage.self, WordEntry.self, Occurrence.self]
    }

    /// `SchemaV2.StudyLanguage` plus the words saved in it (F1.4: each study language has its own).
    @Model
    public final class StudyLanguage {
        #Unique<StudyLanguage>([\.nativeLanguage, \.studyLanguage])

        public var id: UUID
        /// Canonical tag, e.g. "pt-BR".
        public var nativeLanguage: String
        /// Canonical tag, e.g. "en".
        public var studyLanguage: String
        public var createdAt: Date
        /// Set by "Arquivar"/"−" (AD-053); archiving keeps the words.
        public var archivedAt: Date?
        @Relationship(deleteRule: .cascade, inverse: \WordEntry.studyLanguage)
        public var words: [WordEntry] = []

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

    /// One saved word (P2 "Salvar"): unique per (`studyLanguageID`, `key`). Never insert one without
    /// fetching first: `#Unique` makes SwiftData upsert, which would overwrite the saved word.
    @Model
    public final class WordEntry {
        #Unique<WordEntry>([\.studyLanguageID, \.key])

        public var id: UUID
        /// `StudyLanguage.id` of the text the word was saved from; `#Unique` cannot use a relationship.
        public var studyLanguageID: UUID
        public var studyLanguage: StudyLanguage?
        /// Door 2 (`GroupingKey`): written once, at creation, never changed (AD-067).
        public var key: String
        public var lemma: String
        /// `PartOfSpeech` raw value of the first save; `nil` without a class (Q7).
        public var partOfSpeech: String?
        /// Isolated translation by the system translator (AD-058).
        public var translation: String
        public var definition: String?
        /// Simple Markdown. `nil` = not generated yet, `""` = removed by the author (AD-067).
        public var explanation: String?
        public var createdAt: Date
        @Relationship(deleteRule: .cascade, inverse: \Occurrence.word)
        public var occurrences: [Occurrence] = []

        public init(
            id: UUID = UUID(),
            studyLanguageID: UUID,
            key: String,
            lemma: String,
            partOfSpeech: String?,
            translation: String,
            definition: String?,
            explanation: String?,
            createdAt: Date
        ) {
            self.id = id
            self.studyLanguageID = studyLanguageID
            self.key = key
            self.lemma = lemma
            self.partOfSpeech = partOfSpeech
            self.translation = translation
            self.definition = definition
            self.explanation = explanation
            self.createdAt = createdAt
        }
    }

    /// One context of a saved word: the sentence it was found in (F5.1, F5.2).
    @Model
    public final class Occurrence {
        public var id: UUID
        public var word: WordEntry?
        public var sentence: String
        /// The sentence translated on its own by the system translator (Q13).
        public var sentenceTranslation: String
        /// The form found in the text ("ran"; "gave … up" for a split expression).
        public var form: String
        /// `[start, length]` in UTF-16 inside `sentence`; a split expression has 4 numbers.
        public var formRange: [Int]
        /// `RecordOrigin` raw value of the text.
        public var origin: String
        public var sourceAppName: String?
        public var createdAt: Date
        /// Reduced capture (PNG, longest side up to 800 px), only when saved from P4 (door 3, AD-060).
        @Attribute(.externalStorage) public var imageData: Data?

        public init(
            id: UUID = UUID(),
            sentence: String,
            sentenceTranslation: String,
            form: String,
            formRange: [Int],
            origin: String,
            sourceAppName: String?,
            createdAt: Date,
            imageData: Data? = nil
        ) {
            self.id = id
            self.sentence = sentence
            self.sentenceTranslation = sentenceTranslation
            self.form = form
            self.formRange = formRange
            self.origin = origin
            self.sourceAppName = sourceAppName
            self.createdAt = createdAt
            self.imageData = imageData
        }
    }
}

/// The current model versions.
public typealias TranslationRecord = SchemaV1.TranslationRecord
public typealias StudyLanguage = SchemaV3.StudyLanguage
public typealias WordEntry = SchemaV3.WordEntry
public typealias Occurrence = SchemaV3.Occurrence

/// The schema every container opens with.
public typealias CurrentSchema = SchemaV3

/// Door 2 (AD-003): every container is created through this plan. New schema versions are appended
/// to `schemas` with a migration stage; existing versions never change.
public enum VerbulaMigrationPlan: SchemaMigrationPlan {
    public static var schemas: [any VersionedSchema.Type] { [SchemaV1.self, SchemaV2.self, SchemaV3.self] }
    public static var stages: [MigrationStage] {
        [
            .lightweight(fromVersion: SchemaV1.self, toVersion: SchemaV2.self),
            .lightweight(fromVersion: SchemaV2.self, toVersion: SchemaV3.self),
        ]
    }
}
