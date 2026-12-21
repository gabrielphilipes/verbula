import Foundation
import SwiftData
import Testing
@testable import Study
@testable import Translate

/// Phase 3b S3: the full export as a `.zip` (criteria 13–17b, door 3, AD-131).
@Suite("Full export as a zip (3b criteria 13-17b)")
struct FullExportTests {
    static let zone = TimeZone(identifier: "America/Sao_Paulo")!
    /// 2026-12-21 14:52 -03:00
    static let now = Date(timeIntervalSince1970: 1_797_875_520)
    static let stamp = "2026-12-21T14:52:00-03:00"
    static let image = Data([0x89, 0x50, 0x4E, 0x47]) + Data(repeating: 7, count: 150_000)

    static func uuid(_ n: Int) -> UUID {
        UUID(uuidString: String(format: "AAAAAAAA-0000-0000-0000-%012d", n))!
    }

    static func id(_ n: Int) -> String { uuid(n).uuidString.lowercased() }

    /// A scratch folder removed by the caller.
    static func scratch(_ name: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "verbula-full-export-tests/\(name)-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// Two languages (Spanish archived), two words, contexts (one with an image, one split form),
    /// history, a review state and two logs, in a store on disk under `folder`.
    static func populatedContainer(in folder: URL) throws -> ModelContainer {
        let container = try HistoryStoreLocation.makeContainer(url: folder.appending(path: "History.store"))
        let context = ModelContext(container)
        let english = StudyLanguage(id: uuid(1), nativeLanguage: "pt-BR", studyLanguage: "en", createdAt: now)
        let spanish = StudyLanguage(
            id: uuid(2), nativeLanguage: "pt-BR", studyLanguage: "es", createdAt: now.addingTimeInterval(60),
            archivedAt: now.addingTimeInterval(120)
        )
        context.insert(english)
        context.insert(spanish)

        let giveUp = WordEntry(
            id: uuid(10), studyLanguageID: english.id, key: "give up", lemma: "give up", partOfSpeech: "phrasalVerb",
            translation: "desistir", definition: "to stop trying", explanation: "- informal, \"casual\"", createdAt: now
        )
        context.insert(giveUp)
        giveUp.studyLanguage = english
        let hola = WordEntry(
            id: uuid(11), studyLanguageID: spanish.id, key: "hola", lemma: "hola", partOfSpeech: nil,
            translation: "olá", definition: nil, explanation: nil, createdAt: now.addingTimeInterval(30)
        )
        context.insert(hola)
        hola.studyLanguage = spanish

        let split = Occurrence(
            id: uuid(20), sentence: "She gave it up, again.", sentenceTranslation: "Ela desistiu, de novo.",
            form: "gave … up", formRange: [4, 4, 12, 2], origin: "typed", sourceAppName: "Safari", createdAt: now
        )
        context.insert(split)
        split.word = giveUp
        let captured = Occurrence(
            id: uuid(21), sentence: "¡Hola!", sentenceTranslation: "Olá!", form: "Hola", formRange: [1, 4],
            origin: "capture", sourceAppName: nil, createdAt: now.addingTimeInterval(30), imageData: image
        )
        context.insert(captured)
        captured.word = hola

        context.insert(TranslationRecord(
            id: uuid(30), sourceText: "=HYPERLINK(\"x\")", translatedText: "ação", sourceLanguage: "en",
            targetLanguage: "pt-BR", origin: "selection", sourceAppName: "Notes", createdAt: now
        ))

        let state = ReviewState(
            wordID: giveUp.id, state: 2, step: nil, stability: 2.3, difficulty: 5.5,
            due: now.addingTimeInterval(2 * 86_400), lastReview: now
        )
        context.insert(state)
        state.word = giveUp
        let first = ReviewLog(
            id: uuid(40), studyLanguageID: english.id, rating: 3, stateBefore: 0, reviewedAt: now.addingTimeInterval(-60),
            countsForDay: now.addingTimeInterval(-53_520), clearedQueue: false, durationSeconds: 4.5
        )
        context.insert(first)
        first.word = giveUp
        let second = ReviewLog(
            id: uuid(41), studyLanguageID: english.id, rating: 4, stateBefore: 1, reviewedAt: now,
            countsForDay: now.addingTimeInterval(-53_520), clearedQueue: true, durationSeconds: nil
        )
        context.insert(second)
        second.word = giveUp
        try context.save()
        return container
    }

    static func lines(_ url: URL) throws -> [String] {
        let data = try Data(contentsOf: url)
        #expect(Array(data.prefix(3)) == [0xEF, 0xBB, 0xBF])
        var text = String(decoding: data, as: UTF8.self)
        text.removeFirst() // BOM
        #expect(text.hasSuffix("\r\n"))
        return text.components(separatedBy: "\r\n").dropLast()
    }

    static func header(_ names: [String]) -> String { names.joined(separator: ",") }

    // Criteria 13, 14, 10b, 11: every CSV, every row, the image.
    @Test func folderHasEveryRecordWithStoredValues() throws {
        let folder = try Self.scratch("folder")
        defer { try? FileManager.default.removeItem(at: folder) }
        let container = try Self.populatedContainer(in: folder)
        let out = try Self.scratch("out")
        defer { try? FileManager.default.removeItem(at: out) }

        let export = try FullExport.writeFolder(container: container, into: out, now: Self.now, timeZone: Self.zone)
        #expect(export.lastPathComponent == "verbula-export-2026-12-21")

        #expect(try Self.lines(export.appending(path: "languages.csv")) == [
            "id,native_language,study_language,created_at,archived_at",
            "\(Self.id(1)),pt-BR,en,\(Self.stamp),",
            "\(Self.id(2)),pt-BR,es,2026-12-21T14:53:00-03:00,2026-12-21T14:54:00-03:00",
        ])
        #expect(try Self.lines(export.appending(path: "words.csv")) == [
            "id,study_language_id,key,lemma,part_of_speech,translation,definition,explanation,created_at",
            "\(Self.id(10)),\(Self.id(1)),give up,give up,phrasalVerb,desistir,to stop trying,\"'- informal, \"\"casual\"\"\",\(Self.stamp)",
            "\(Self.id(11)),\(Self.id(2)),hola,hola,,olá,,,2026-12-21T14:52:30-03:00",
        ])
        #expect(try Self.lines(export.appending(path: "contexts.csv")) == [
            "id,word_id,sentence,sentence_translation,form,form_range,origin,source_app,created_at,image_file",
            "\(Self.id(20)),\(Self.id(10)),\"She gave it up, again.\",\"Ela desistiu, de novo.\",gave … up,4 4 12 2,typed,Safari,\(Self.stamp),",
            "\(Self.id(21)),\(Self.id(11)),¡Hola!,Olá!,Hola,1 4,capture,,2026-12-21T14:52:30-03:00,images/\(Self.id(21)).png",
        ])
        #expect(try Self.lines(export.appending(path: "history.csv")) == [
            "id,source_text,translated_text,source_language,target_language,origin,source_app,created_at",
            "\(Self.id(30)),\"'=HYPERLINK(\"\"x\"\")\",ação,en,pt-BR,selection,Notes,\(Self.stamp)",
        ])
        #expect(try Self.lines(export.appending(path: "review_states.csv")) == [
            "word_id,state,step,stability,difficulty,due,last_review",
            "\(Self.id(10)),2,,2.3,5.5,2026-12-23T14:52:00-03:00,\(Self.stamp)",
        ])
        #expect(try Self.lines(export.appending(path: "review_logs.csv")) == [
            "id,word_id,study_language_id,rating,state_before,reviewed_at,counts_for_day,cleared_queue,duration_seconds",
            "\(Self.id(40)),\(Self.id(10)),\(Self.id(1)),3,0,2026-12-21T14:51:00-03:00,2026-12-21T00:00:00-03:00,false,4.5",
            "\(Self.id(41)),\(Self.id(10)),\(Self.id(1)),4,1,\(Self.stamp),2026-12-21T00:00:00-03:00,true,",
        ])

        let images = try FileManager.default.contentsOfDirectory(atPath: export.appending(path: "images").path(percentEncoded: false))
        #expect(images == ["\(Self.id(21)).png"])
        #expect(try Data(contentsOf: export.appending(path: "images/\(Self.id(21)).png")) == Self.image)
    }

    // Criterion 14: an empty store gives only the headers.
    @Test func emptyStoreGivesHeadersOnly() throws {
        let container = try HistoryStoreLocation.makeInMemoryContainer()
        let out = try Self.scratch("empty")
        defer { try? FileManager.default.removeItem(at: out) }

        let export = try FullExport.writeFolder(container: container, into: out, now: Self.now, timeZone: Self.zone)

        let expected: [(String, [String])] = [
            ("languages.csv", FullExport.languagesHeader), ("words.csv", FullExport.wordsHeader),
            ("contexts.csv", FullExport.contextsHeader), ("history.csv", FullExport.historyHeader),
            ("review_states.csv", FullExport.reviewStatesHeader), ("review_logs.csv", FullExport.reviewLogsHeader),
        ]
        for (file, header) in expected {
            #expect(try Self.lines(export.appending(path: file)) == [Self.header(header)])
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: export.appending(path: "images").path(percentEncoded: false)).isEmpty)
    }

    /// Unzips with `ditto`, the way Finder does.
    static func unzip(_ zip: URL, into folder: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = ["-x", "-k", zip.path(percentEncoded: false), folder.path(percentEncoded: false)]
        try process.run()
        process.waitUntilExit()
        #expect(process.terminationStatus == 0)
    }

    static func entries(_ folder: URL) -> Set<String> {
        let enumerator = FileManager.default.enumerator(atPath: folder.path(percentEncoded: false))
        return Set((enumerator?.allObjects as? [String]) ?? [])
    }

    // Criteria 13, 15: the zip at a new and at an existing destination; the work folders leave.
    @Test func zipReachesTheDestinationAndTheWorkFolderLeaves() throws {
        let folder = try Self.scratch("zip")
        defer { try? FileManager.default.removeItem(at: folder) }
        let container = try Self.populatedContainer(in: folder.appending(path: "store", directoryHint: .isDirectory))
        let workRoot = folder.appending(path: "work", directoryHint: .isDirectory)
        let destination = folder.appending(path: "Verbula – exportação 2026-12-21.zip")

        try FullExport.export(container: container, to: destination, now: Self.now, timeZone: Self.zone, workRoot: workRoot)
        // Again over the existing file (replaceItemAt).
        try FullExport.export(container: container, to: destination, now: Self.now, timeZone: Self.zone, workRoot: workRoot)

        #expect(try FileManager.default.contentsOfDirectory(atPath: workRoot.path(percentEncoded: false)).isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false)).sorted() == [
            "Verbula – exportação 2026-12-21.zip", "store", "work",
        ])

        let unzipped = folder.appending(path: "unzipped", directoryHint: .isDirectory)
        try Self.unzip(destination, into: unzipped)
        let root = "verbula-export-2026-12-21"
        #expect(Self.entries(unzipped) == [
            root, "\(root)/languages.csv", "\(root)/words.csv", "\(root)/contexts.csv", "\(root)/history.csv",
            "\(root)/review_states.csv", "\(root)/review_logs.csv", "\(root)/images",
            "\(root)/images/\(Self.id(21)).png",
        ])
        let export = unzipped.appending(path: root, directoryHint: .isDirectory)
        #expect(try Data(contentsOf: export.appending(path: "images/\(Self.id(21)).png")) == Self.image)
        #expect(try Self.lines(export.appending(path: "history.csv"))[1].contains(",ação,"))
    }

    // Criteria 15, 16: a destination that cannot be written gets nothing; no work folder stays.
    @Test func failureLeavesNothingAtTheDestination() throws {
        let folder = try Self.scratch("fail")
        let locked = folder.appending(path: "locked", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: locked, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: locked.path(percentEncoded: false))
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked.path(percentEncoded: false))
            try? FileManager.default.removeItem(at: folder)
        }
        let container = try Self.populatedContainer(in: folder.appending(path: "store", directoryHint: .isDirectory))
        let workRoot = folder.appending(path: "work", directoryHint: .isDirectory)
        let destination = locked.appending(path: "export.zip")

        #expect(throws: (any Error).self) {
            try FullExport.export(container: container, to: destination, now: Self.now, timeZone: Self.zone, workRoot: workRoot)
        }

        #expect(!FileManager.default.fileExists(atPath: destination.path(percentEncoded: false)))
        #expect(try FileManager.default.contentsOfDirectory(atPath: locked.path(percentEncoded: false)).isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: workRoot.path(percentEncoded: false)).isEmpty)
    }

    // Criterion 16: an existing file stays as it was when the export fails.
    @Test func failureKeepsAnExistingDestination() throws {
        let folder = try Self.scratch("keep")
        let locked = folder.appending(path: "locked", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: locked, withIntermediateDirectories: true)
        let destination = locked.appending(path: "export.zip")
        try Data("old".utf8).write(to: destination)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: locked.path(percentEncoded: false))
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked.path(percentEncoded: false))
            try? FileManager.default.removeItem(at: folder)
        }
        let container = try Self.populatedContainer(in: folder.appending(path: "store", directoryHint: .isDirectory))
        let workRoot = folder.appending(path: "work", directoryHint: .isDirectory)

        #expect(throws: (any Error).self) {
            try FullExport.export(container: container, to: destination, now: Self.now, timeZone: Self.zone, workRoot: workRoot)
        }

        #expect(try Data(contentsOf: destination) == Data("old".utf8))
        #expect(try FileManager.default.contentsOfDirectory(atPath: workRoot.path(percentEncoded: false)).isEmpty)
    }

    // Criterion 17b: what an interrupted export left is removed at launch.
    @Test func leftoversAreRemoved() throws {
        let folder = try Self.scratch("leftovers")
        defer { try? FileManager.default.removeItem(at: folder) }
        let workRoot = folder.appending(path: FullExport.workFolderName, directoryHint: .isDirectory)
        let stale = workRoot.appending(path: "\(UUID().uuidString)/verbula-export-2026-12-20", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: stale, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: stale.appending(path: "words.csv"))

        FullExport.removeLeftovers(workRoot: workRoot)

        #expect(!FileManager.default.fileExists(atPath: workRoot.path(percentEncoded: false)))
        #expect(FullExport.defaultWorkRoot.lastPathComponent == "verbula-export-work")
        #expect(FullExport.defaultWorkRoot.deletingLastPathComponent().standardizedFileURL
            == FileManager.default.temporaryDirectory.standardizedFileURL)
    }
}
