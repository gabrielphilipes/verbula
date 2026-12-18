import Foundation
import Testing

/// Criterion 8, Must never "Ler sem o seu gesto" (AD-020): `SelectionReader` and `CaptureFlow` are
/// used only by `Triggers.swift` (shortcuts, Services, P0 items, J4-empty buttons). Their own
/// definition files and the tests are the only other places that may name them.
@Suite("Only Triggers reads the selection or the screen (criterion 8)")
struct GestureOnlyTests {
    static let guarded = ["SelectionReader", "CaptureFlow"]
    static let allowedFiles: Set<String> = ["Triggers.swift", "SelectionReader.swift", "CaptureFlow.swift"]

    /// Removes `//` and `/* */` comments, so documentation may mention the types.
    static func code(_ source: String) -> String {
        var result = source.replacing(#/\/\*[\s\S]*?\*\//#, with: "")
        result = result.replacing(#/\/\/[^\n]*/#, with: "")
        return result
    }

    static func references(in source: String, to names: [String] = guarded) -> [String] {
        let code = code(source)
        return names.filter { name in
            // Simple word boundaries: the default (Unicode) ones do not break at "Name.member".
            code.contains(try! Regex("\\b\(name)\\b").wordBoundaryKind(.simple))
        }
    }

    @Test func patternFindsUsesAndIgnoresCommentsAndLongerNames() {
        #expect(Self.references(in: "let r = SelectionReader(accessibility: a)") == ["SelectionReader"])
        #expect(Self.references(in: "await flow.run(); let f: CaptureFlow") == ["CaptureFlow"])
        #expect(Self.references(in: "// SelectionReader is called by Triggers\n/* CaptureFlow */").isEmpty)
        #expect(Self.references(in: "SystemSelectionReaderAdapter()").isEmpty)
    }

    @Test func onlyTriggersReferencesTheReaders() throws {
        let repo = URL(filePath: #filePath)
            .deletingLastPathComponent() // VerbulaKitTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // VerbulaKit
            .deletingLastPathComponent() // repository root
        let roots = [repo.appending(path: "Verbula"), repo.appending(path: "VerbulaKit/Sources")]

        var offenders: [String] = []
        var scanned = 0
        for root in roots {
            let files = try #require(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil))
                .compactMap { $0 as? URL }
                .filter { $0.pathExtension == "swift" }
            for file in files {
                scanned += 1
                guard !Self.allowedFiles.contains(file.lastPathComponent) else { continue }
                let found = Self.references(in: try String(contentsOf: file, encoding: .utf8))
                if !found.isEmpty { offenders.append("\(file.lastPathComponent): \(found.joined(separator: ", "))") }
            }
        }
        #expect(scanned > 10)
        #expect(offenders.isEmpty, "\(offenders)")
    }

    /// Criterion 26, Must never "Permissão no onboarding": nothing in `Verbula/Onboarding/` prompts
    /// for a permission or reads the selection or the screen.
    static let onboardingGuarded = [
        "PermissionGate", "PermissionPromptController", "SelectionReader", "CaptureFlow",
        "UNUserNotificationCenter", "requestAuthorization",
    ]

    @Test func onboardingPatternFindsEachName() {
        #expect(Self.references(in: "gate.decide(.x); let g: PermissionGate", to: Self.onboardingGuarded) == ["PermissionGate"])
        #expect(Self.references(in: "UNUserNotificationCenter.current().requestAuthorization(options: [])", to: Self.onboardingGuarded)
            == ["UNUserNotificationCenter", "requestAuthorization"])
        #expect(Self.references(in: "// PermissionPromptController is not used here", to: Self.onboardingGuarded).isEmpty)
    }

    @Test func onboardingNeverPromptsNorReads() throws {
        let folder = URL(filePath: #filePath)
            .deletingLastPathComponent() // VerbulaKitTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // VerbulaKit
            .deletingLastPathComponent() // repository root
            .appending(path: "Verbula/Onboarding")
        let files = try #require(FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil))
            .compactMap { $0 as? URL }
            .filter { $0.pathExtension == "swift" }
        var offenders: [String] = []
        for file in files {
            let found = Self.references(in: try String(contentsOf: file, encoding: .utf8), to: Self.onboardingGuarded)
            if !found.isEmpty { offenders.append("\(file.lastPathComponent): \(found.joined(separator: ", "))") }
        }
        #expect(files.count >= 5)
        #expect(offenders.isEmpty, "\(offenders)")
    }
}
