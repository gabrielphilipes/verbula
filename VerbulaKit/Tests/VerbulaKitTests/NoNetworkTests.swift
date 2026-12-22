import Foundation
import Testing

/// Criterion 30, Must never "Text leaving the Mac": no source of the app or the package may import
/// the Network framework or use the URL loading or Network connection APIs.
@Suite("No network code (criterion 30)")
struct NoNetworkTests {
    static var forbidden: [(name: String, pattern: Regex<Substring>)] { [
        ("import Network", #/^\s*(?:@\w+\s+)*import\s+(?:\w+\s+)?Network(?:\.\w+)?\s*$/#.anchorsMatchLineEndings()),
        ("URLSession", #/URLSession/#),
        ("NWConnection", #/NWConnection/#),
    ] }

    static func violations(in source: String) -> [String] {
        forbidden.compactMap { source.contains($0.pattern) ? $0.name : nil }
    }

    @Test func patternsCatchTheForbiddenSymbols() {
        #expect(Self.violations(in: "import Network\n") == ["import Network"])
        #expect(Self.violations(in: "@preconcurrency import Network") == ["import Network"])
        #expect(Self.violations(in: "import class Network.NWPath") == ["import Network"])
        #expect(Self.violations(in: "let s = URL" + "Session.shared") == ["URLSession"])
        #expect(Self.violations(in: "NW" + "Connection(host: h, port: p, using: .tcp)") == ["NWConnection"])
        #expect(Self.violations(in: "import NetworkExtras\nimport Foundation").isEmpty)
    }

    @Test func appAndPackageSourcesHaveNoNetworkCode() throws {
        let repo = URL(filePath: #filePath)
            .deletingLastPathComponent() // VerbulaKitTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // VerbulaKit
            .deletingLastPathComponent() // repository root
        let roots = [repo.appending(path: "Verbula"), repo.appending(path: "VerbulaKit/Sources")]

        var scanned = 0
        // Phase 2a criterion 40: the card's modules are scanned too; phase 3c criterion 33: Writing.
        for module in ["Lexicon", "Study", "Writing"] {
            #expect(FileManager.default.fileExists(atPath: repo.appending(path: "VerbulaKit/Sources/\(module)").path))
        }
        for root in roots {
            let files = try #require(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil))
                .compactMap { $0 as? URL }
                .filter { $0.pathExtension == "swift" }
            #expect(!files.isEmpty, "\(root.path)")
            for file in files {
                scanned += 1
                let found = Self.violations(in: try String(contentsOf: file, encoding: .utf8))
                #expect(found.isEmpty, "\(file.lastPathComponent): \(found)")
            }
        }
        #expect(scanned > 10)
    }
}
