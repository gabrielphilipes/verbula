import Foundation
import Testing

/// Criterion 37 / AD-009: no type in VerbulaKit may keep a `TranslationSession` in a stored property.
@Suite("No stored TranslationSession (criterion 37)")
struct SessionStorageTests {
    /// `var|let name: <...>TranslationSession<not followed by .>` - matches `TranslationSession`,
    /// `TranslationSession?`, `[TranslationSession]`, `Optional<TranslationSession>`, but not
    /// `TranslationSession.Configuration` nor parameters (which have no `var`/`let`).
    static var storedSession: Regex<Substring> { #/\b(?:var|let)\s+\w+\s*:\s*[^=\n{]*?\bTranslationSession\b(?!\s*\.)/# }

    static func offendingLines(in source: String) -> [String] {
        source.split(separator: "\n", omittingEmptySubsequences: false)
            .map(String.init)
            .filter { line in
                let code = line.split(separator: "//", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? ""
                return code.contains(storedSession)
            }
    }

    @Test func patternCatchesStoredSessionsOnly() {
        let bad = [
            "private var session: TranslationSession?",
            "let session: TranslationSession",
            "    weak var s : TranslationSession!",
            "var sessions: [TranslationSession] = []",
            "var s: Optional<TranslationSession>",
        ]
        let good = [
            "public private(set) var configuration: TranslationSession.Configuration?",
            "public func run(with session: TranslationSession) async {",
            "nonisolated(unsafe) let session = session",
            "// var session: TranslationSession",
        ]
        for line in bad { #expect(!Self.offendingLines(in: line).isEmpty, "\(line)") }
        for line in good { #expect(Self.offendingLines(in: line).isEmpty, "\(line)") }
    }

    @Test func noTypeStoresATranslationSession() throws {
        let sources = URL(filePath: #filePath)
            .deletingLastPathComponent() // VerbulaKitTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // VerbulaKit
            .appending(path: "Sources")
        let files = try #require(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil))
            .compactMap { $0 as? URL }
            .filter { $0.pathExtension == "swift" }
        #expect(files.contains { $0.lastPathComponent == "AppleTranslationProvider.swift" })

        for file in files {
            let offending = Self.offendingLines(in: try String(contentsOf: file, encoding: .utf8))
            #expect(offending.isEmpty, "\(file.lastPathComponent): \(offending)")
        }
    }
}
