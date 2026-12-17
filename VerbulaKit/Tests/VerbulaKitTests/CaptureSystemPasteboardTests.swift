import AppKit
import Foundation
import Testing
@testable import Capture

/// `SystemCapturePasteboard` on a private named pasteboard; the general pasteboard is never touched.
@MainActor
@Suite("SystemCapturePasteboard snapshot and restore (criterion 36, D6)")
struct CaptureSystemPasteboardTests {
    @Test func restoresEveryItemAndTypeMarkedTransient() {
        let board = NSPasteboard(name: .init("io.github.gabrielphilipes.verbula.tests.\(UUID().uuidString)"))
        defer { board.releaseGlobally() }
        let pasteboard = SystemCapturePasteboard(pasteboard: board)

        let first = NSPasteboardItem()
        first.setString("hello", forType: .string)
        first.setString("<b>hello</b>", forType: .html)
        let second = NSPasteboardItem()
        second.setString("https://example.com", forType: .URL)
        board.clearContents()
        board.writeObjects([first, second])
        let snapshot = pasteboard.snapshot()
        #expect(snapshot.items.count == 2)

        board.clearContents()
        board.setData(pngData(), forType: .png)
        let changed = pasteboard.changeCount
        #expect(pasteboard.imageData() != nil)

        pasteboard.restore(snapshot)

        #expect(pasteboard.changeCount != changed)
        #expect(pasteboard.imageData() == nil)
        let items = board.pasteboardItems ?? []
        #expect(items.count == 2)
        #expect(items.first?.string(forType: .string) == "hello")
        #expect(items.first?.string(forType: .html) == "<b>hello</b>")
        #expect(items.last?.string(forType: .URL) == "https://example.com")
        #expect(items.allSatisfy { $0.types.contains(SystemCapturePasteboard.transientType) })
    }

    @Test func restoringAnEmptySnapshotClearsThePasteboard() {
        let board = NSPasteboard(name: .init("io.github.gabrielphilipes.verbula.tests.\(UUID().uuidString)"))
        defer { board.releaseGlobally() }
        board.clearContents()
        board.setData(pngData(), forType: .png)
        SystemCapturePasteboard(pasteboard: board).restore(PasteboardSnapshot(items: []))
        #expect((board.pasteboardItems ?? []).isEmpty)
    }
}
