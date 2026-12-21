import Foundation
import SwiftData
import Translate

/// Phase 3b S3 (criteria 13–17b, door 3, AD-131): everything the Verbula keeps, as a `.zip` of the
/// folder `verbula-export-<yyyy-MM-dd>/` with one CSV per kind of record, linked by ids, and
/// `images/<occurrence id>.png` for every context with a capture.
///
/// The store is read in its own `ModelContext` (AD-103), so this runs off the main thread with a
/// `ModelContainer` (Sendable) and never touches the shared main context. Nothing reaches the
/// destination until the whole `.zip` exists on the destination's volume (Must never "Exportação
/// incompleta", H2).
public enum FullExport {
    // MARK: Door 3 headers (one-way)

    public static let languagesHeader = ["id", "native_language", "study_language", "created_at", "archived_at"]
    public static let wordsHeader = [
        "id", "study_language_id", "key", "lemma", "part_of_speech", "translation", "definition", "explanation",
        "created_at",
    ]
    public static let contextsHeader = [
        "id", "word_id", "sentence", "sentence_translation", "form", "form_range", "origin", "source_app",
        "created_at", "image_file",
    ]
    public static let historyHeader = [
        "id", "source_text", "translated_text", "source_language", "target_language", "origin", "source_app",
        "created_at",
    ]
    public static let reviewStatesHeader = ["word_id", "state", "step", "stability", "difficulty", "due", "last_review"]
    public static let reviewLogsHeader = [
        "id", "word_id", "study_language_id", "rating", "state_before", "reviewed_at", "counts_for_day",
        "cleared_queue", "duration_seconds",
    ]

    /// The app's own temporary folder for exports (criterion 17b): every export works in a
    /// `<uuid>` folder inside it.
    public static let workFolderName = "verbula-export-work"

    public static var defaultWorkRoot: URL {
        FileManager.default.temporaryDirectory.appending(path: workFolderName, directoryHint: .isDirectory)
    }

    /// `verbula-export-<yyyy-MM-dd>` in the local calendar.
    public static func folderName(date: Date, timeZone: TimeZone = .autoupdatingCurrent) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return "verbula-export-\(formatter.string(from: date))"
    }

    // MARK: The folder (criteria 13, 14)

    /// Reads every record of `container` in an own context and writes the door 3 folder inside
    /// `parent`. Returns the folder. Throws on any read or write failure.
    @discardableResult
    public static func writeFolder(
        container: ModelContainer,
        into parent: URL,
        now: Date = .now,
        timeZone: TimeZone = .autoupdatingCurrent
    ) throws -> URL {
        let context = ModelContext(container)
        context.autosaveEnabled = false
        let fileManager = FileManager.default
        let folder = parent.appending(path: folderName(date: now, timeZone: timeZone), directoryHint: .isDirectory)
        let images = folder.appending(path: "images", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: images, withIntermediateDirectories: true)

        // languages.csv: archived ones too (criterion 13).
        var languages = CSVWriter(header: languagesHeader, timeZone: timeZone)
        for language in try context.fetch(FetchDescriptor<StudyLanguage>(sortBy: [SortDescriptor(\.createdAt)])) {
            languages.append([
                CSVWriter.id(language.id),
                .raw(language.nativeLanguage),
                .raw(language.studyLanguage),
                languages.date(language.createdAt),
                languages.date(language.archivedAt),
            ])
        }
        try languages.data.write(to: folder.appending(path: "languages.csv"), options: .atomic)

        // words.csv
        var words = CSVWriter(header: wordsHeader, timeZone: timeZone)
        for word in try context.fetch(FetchDescriptor<WordEntry>(sortBy: [SortDescriptor(\.createdAt)])) {
            words.append([
                CSVWriter.id(word.id),
                CSVWriter.id(word.studyLanguageID),
                .text(word.key),
                .text(word.lemma),
                .raw(word.partOfSpeech),
                .text(word.translation),
                .text(word.definition),
                .text(word.explanation),
                words.date(word.createdAt),
            ])
        }
        try words.data.write(to: folder.appending(path: "words.csv"), options: .atomic)

        // contexts.csv and images/ (one image at a time, so memory stays flat).
        var contexts = CSVWriter(header: contextsHeader, timeZone: timeZone)
        for occurrence in try context.fetch(FetchDescriptor<Occurrence>(sortBy: [SortDescriptor(\.createdAt)])) {
            var imageFile: String?
            if let data = occurrence.imageData {
                let name = "\(occurrence.id.uuidString.lowercased()).png"
                try data.write(to: images.appending(path: name), options: .atomic)
                imageFile = "images/\(name)"
            }
            contexts.append([
                CSVWriter.id(occurrence.id),
                CSVWriter.id(occurrence.word?.id),
                .text(occurrence.sentence),
                .text(occurrence.sentenceTranslation),
                .text(occurrence.form),
                .raw(occurrence.formRange.map(String.init).joined(separator: " ")),
                .raw(occurrence.origin),
                .text(occurrence.sourceAppName),
                contexts.date(occurrence.createdAt),
                .raw(imageFile),
            ])
        }
        try contexts.data.write(to: folder.appending(path: "contexts.csv"), options: .atomic)

        // history.csv
        var history = CSVWriter(header: historyHeader, timeZone: timeZone)
        for record in try context.fetch(FetchDescriptor<TranslationRecord>(sortBy: [SortDescriptor(\.createdAt)])) {
            history.append([
                CSVWriter.id(record.id),
                .text(record.sourceText),
                .text(record.translatedText),
                .raw(record.sourceLanguage),
                .raw(record.targetLanguage),
                .raw(record.origin),
                .text(record.sourceAppName),
                history.date(record.createdAt),
            ])
        }
        try history.data.write(to: folder.appending(path: "history.csv"), options: .atomic)

        // review_states.csv: stored values, `state` 1–3.
        var states = CSVWriter(header: reviewStatesHeader, timeZone: timeZone)
        for state in try context.fetch(FetchDescriptor<ReviewState>(sortBy: [SortDescriptor(\.due)])) {
            states.append([
                CSVWriter.id(state.wordID),
                CSVWriter.number(state.state),
                CSVWriter.number(state.step),
                CSVWriter.number(state.stability),
                CSVWriter.number(state.difficulty),
                states.date(state.due),
                states.date(state.lastReview),
            ])
        }
        try states.data.write(to: folder.appending(path: "review_states.csv"), options: .atomic)

        // review_logs.csv: stored values, `rating` 1–4, `state_before` 0–3.
        var logs = CSVWriter(header: reviewLogsHeader, timeZone: timeZone)
        for log in try context.fetch(FetchDescriptor<ReviewLog>(sortBy: [SortDescriptor(\.reviewedAt)])) {
            logs.append([
                CSVWriter.id(log.id),
                CSVWriter.id(log.word?.id),
                CSVWriter.id(log.studyLanguageID),
                CSVWriter.number(log.rating),
                CSVWriter.number(log.stateBefore),
                logs.date(log.reviewedAt),
                logs.date(log.countsForDay),
                CSVWriter.bool(log.clearedQueue),
                CSVWriter.number(log.durationSeconds),
            ])
        }
        try logs.data.write(to: folder.appending(path: "review_logs.csv"), options: .atomic)

        return folder
    }

    // MARK: The zip at the destination (criteria 15, 16)

    /// Criterion 15: the folder in `workRoot/<uuid>/`, the `.zip` from `NSFileCoordinator`
    /// (`.forUploading`), copied inside the coordinator block to an `itemReplacementDirectory` on the
    /// destination's volume, then `replaceItemAt` (or a move when nothing is there yet). Both
    /// temporary folders are removed on success and on failure; any failure throws and leaves the
    /// destination as it was (criterion 16).
    public static func export(
        container: ModelContainer,
        to destination: URL,
        now: Date = .now,
        timeZone: TimeZone = .autoupdatingCurrent,
        workRoot: URL = FullExport.defaultWorkRoot
    ) throws {
        let fileManager = FileManager.default
        let work = workRoot.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? fileManager.removeItem(at: work) }
        try fileManager.createDirectory(at: work, withIntermediateDirectories: true)
        let folder = try writeFolder(container: container, into: work, now: now, timeZone: timeZone)

        // The volume of the destination: the file when it exists, its folder otherwise.
        let volumeHint = fileManager.fileExists(atPath: destination.path(percentEncoded: false))
            ? destination : destination.deletingLastPathComponent()
        let replacement = try fileManager.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: volumeHint, create: true
        )
        defer { try? fileManager.removeItem(at: replacement) }
        let staged = replacement.appending(path: destination.lastPathComponent)

        // The zip only exists while the block runs (External behavior): copy it out inside.
        var coordinationError: NSError?
        var copyError: (any Error)?
        NSFileCoordinator().coordinate(readingItemAt: folder, options: .forUploading, error: &coordinationError) { zip in
            do {
                try fileManager.copyItem(at: zip, to: staged)
            } catch {
                copyError = error
            }
        }
        if let coordinationError { throw coordinationError }
        if let copyError { throw copyError }

        if fileManager.fileExists(atPath: destination.path(percentEncoded: false)) {
            _ = try fileManager.replaceItemAt(destination, withItemAt: staged)
        } else {
            try fileManager.moveItem(at: staged, to: destination)
        }
    }

    // MARK: Leftovers (criterion 17b)

    /// Removes what an interrupted export left in the app's work folder (H5). Call it at launch,
    /// when no export is running.
    public static func removeLeftovers(workRoot: URL = FullExport.defaultWorkRoot) {
        try? FileManager.default.removeItem(at: workRoot)
    }
}
