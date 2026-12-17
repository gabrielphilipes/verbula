import CoreGraphics
import Foundation
import Synchronization
import Testing
@testable import Capture

/// AX answers set by the test; records the calls and whether they ran on the main thread.
final class FakeAccessibility: AccessibilityTextReading {
    struct Call: Sendable {
        let pid: pid_t
        let timeout: Float
        let onMainThread: Bool
    }

    private let state = Mutex<(answer: AccessibilityRead, calls: [Call])>((.failed(code: -25212), []))

    var answer: AccessibilityRead {
        get { state.withLock { $0.answer } }
        set { state.withLock { $0.answer = newValue } }
    }

    var calls: [Call] { state.withLock { $0.calls } }

    func selectedText(pid: pid_t, messagingTimeout: Float) -> AccessibilityRead {
        state.withLock {
            $0.calls.append(Call(pid: pid, timeout: messagingTimeout, onMainThread: Thread.isMainThread))
            return $0.answer
        }
    }
}

/// A pasteboard in memory. `onCommandC` lets the "app" answer the ⌘C.
@MainActor
final class FakeGeneralPasteboard: PasteboardAccess {
    private(set) var changeCount = 0
    private(set) var items: [PasteboardItemSnapshot] = []
    private(set) var restores: [String] = []

    var types: [String] { items.flatMap { $0.entries.map(\.type) } }

    func snapshot() -> PasteboardSnapshot { PasteboardSnapshot(items: items) }

    func string() -> String? {
        for item in items {
            if let entry = item.entries.first(where: { $0.type == "public.utf8-plain-text" }) {
                return String(data: entry.data, encoding: .utf8)
            }
        }
        return nil
    }

    func restore(_ snapshot: PasteboardSnapshot, addingType extraType: String) {
        changeCount += 1
        restores.append(extraType)
        items = snapshot.items.map { item in
            var item = item
            item.entries.append(.init(type: extraType, data: Data()))
            return item
        }
    }

    /// Another app writes (a copy): new change count, new items.
    func write(_ items: [PasteboardItemSnapshot]) {
        changeCount += 1
        self.items = items
    }

    func copyText(_ text: String) {
        write([Self.textItem(text)])
    }

    static func textItem(_ text: String) -> PasteboardItemSnapshot {
        PasteboardItemSnapshot(entries: [.init(type: "public.utf8-plain-text", data: Data(text.utf8))])
    }
}

@MainActor
final class FakeKeyEvents: KeyEventPosting {
    private(set) var posted: [(stroke: KeyStroke, pid: pid_t)] = []
    var onPost: ((KeyStroke) -> Void)?

    func post(_ stroke: KeyStroke, to pid: pid_t) {
        posted.append((stroke, pid))
        onPost?(stroke)
    }
}

@MainActor
final class FakeFrontmost: FrontmostAppProviding {
    var frontmostPID: pid_t?
}

@MainActor
@Suite("Selection reader (criteria 3-6, 37-39)")
struct SelectionReaderTests {
    let ax = FakeAccessibility()
    let events = FakeKeyEvents()
    let pasteboard = FakeGeneralPasteboard()
    let front = FakeFrontmost()
    let clock = TestClock()
    let reader: SelectionReader
    let safari = SourceApp(pid: 501, name: "Safari")

    init() {
        front.frontmostPID = 501
        reader = SelectionReader(accessibility: ax, events: events, pasteboard: pasteboard, frontmost: front, clock: clock)
    }

    /// Moves the test clock `total` forward in poll steps, letting the reader run between steps.
    private func advance(_ total: Duration) async {
        var moved: Duration = .zero
        while moved < total {
            _ = await eventually { clock.sleeperCount > 0 }
            clock.advance(by: SelectionReader.pollInterval)
            moved += SelectionReader.pollInterval
            await Task.yield()
        }
    }

    /// The "app" copies `text` when the keyUp of ⌘C arrives.
    private func appCopiesOnCommandC(_ text: String) {
        events.onPost = { [pasteboard] stroke in
            if !stroke.isKeyDown { pasteboard.copyText(text) }
        }
    }

    // MARK: Criterion 3: AX first

    @Test func axTextIsUsedWithoutCommandC() async {
        ax.answer = .text("the build keeps failing")
        #expect(await reader.read(from: safari) == .text("the build keeps failing"))
        #expect(events.posted.isEmpty)
        #expect(pasteboard.changeCount == 0)
        #expect(!reader.isReading)
    }

    @Test func axErrorFallsBackToCommandC() async {
        ax.answer = .failed(code: -25204)
        appCopiesOnCommandC("from Orca")
        #expect(await reader.read(from: safari) == .text("from Orca"))
        #expect(events.posted.count == 2)
    }

    @Test func axEmptyTextFallsBackToCommandC() async {
        ax.answer = .text("")
        appCopiesOnCommandC("copied")
        #expect(await reader.read(from: safari) == .text("copied"))
        #expect(events.posted.count == 2)
    }

    // MARK: Criterion 4: only to the pid, exactly ⌘C

    @Test func commandCGoesOnlyToTheTriggerPidWithCommandFlagOnly() async {
        appCopiesOnCommandC("x")
        _ = await reader.read(from: safari)
        #expect(events.posted.map(\.pid) == [501, 501])
        #expect(events.posted.map(\.stroke) == [
            KeyStroke(keyCode: 8, isKeyDown: true, flags: CGEventFlags.maskCommand.rawValue),
            KeyStroke(keyCode: 8, isKeyDown: false, flags: CGEventFlags.maskCommand.rawValue),
        ])
    }

    @Test func frontmostChangedSendsNothingAndOpensEmpty() async {
        front.frontmostPID = 777
        #expect(await reader.read(from: safari) == .empty)
        #expect(events.posted.isEmpty)
        #expect(pasteboard.changeCount == 0)
        #expect(!reader.isReading)
    }

    @Test func noSourceAppIsEmpty() async {
        #expect(await reader.read(from: nil) == .empty)
        #expect(ax.calls.isEmpty)
        #expect(events.posted.isEmpty)
    }

    // MARK: Criterion 5: restore the pasteboard

    @Test func imageAndTextAreRestoredWithTheSameTypesAndData() async {
        let image = PasteboardItemSnapshot(entries: [
            .init(type: "public.png", data: Data([0x89, 0x50, 0x4E, 0x47])),
            .init(type: "public.tiff", data: Data([1, 2, 3])),
        ])
        let text = FakeGeneralPasteboard.textItem("previous")
        pasteboard.write([image, text])
        appCopiesOnCommandC("selected")

        #expect(await reader.read(from: safari) == .text("selected"))
        let restored = pasteboard.items.map { $0.entries.filter { $0.type != SelectionReader.transientType } }
        #expect(restored == [image.entries, text.entries])
    }

    @Test func emptyPasteboardIsEmptyAgain() async {
        appCopiesOnCommandC("selected")
        #expect(await reader.read(from: safari) == .text("selected"))
        #expect(pasteboard.items.isEmpty)
    }

    /// D4: the restore write carries `TransientType`.
    @Test func restoreWriteIsTransient() async {
        pasteboard.copyText("previous")
        appCopiesOnCommandC("selected")
        _ = await reader.read(from: safari)
        #expect(pasteboard.restores == ["org.nspasteboard.TransientType"])
        #expect(pasteboard.types.contains("org.nspasteboard.TransientType"))
    }

    @Test func copyWithinThreeHundredMillisecondsIsRead() async {
        pasteboard.copyText("previous")
        let read = Task { await reader.read(from: safari) }
        await advance(.milliseconds(290))
        pasteboard.copyText("late but in time")
        await advance(.milliseconds(10))
        #expect(await read.value == .text("late but in time"))
        #expect(pasteboard.string() == "previous")
    }

    /// Copy at 400 ms → P1 empty and the previous pasteboard restored.
    @Test func copyAtFourHundredMillisecondsIsDiscardedAndRestored() async {
        pasteboard.copyText("previous")
        let read = Task { await reader.read(from: safari) }
        await advance(.milliseconds(300))
        #expect(await read.value == .empty)
        #expect(reader.isReading)

        await advance(.milliseconds(100))
        pasteboard.copyText("selected, too late")
        await advance(.milliseconds(10))
        #expect(await eventually { !reader.isReading })
        #expect(pasteboard.string() == "previous")
        #expect(pasteboard.restores.count == 1)
    }

    /// Copy at 2.5 s → nothing restored (the app's copy stays).
    @Test func copyAfterTheWindowIsKept() async {
        pasteboard.copyText("previous")
        let read = Task { await reader.read(from: safari) }
        await advance(.milliseconds(300))
        #expect(await read.value == .empty)
        await advance(.seconds(2))
        #expect(await eventually { !reader.isReading })
        // The window is over (2.3 s); nothing polls any more. The app's copy lands at 2.5 s.
        #expect(clock.sleeperCount == 0)
        pasteboard.copyText("app copy at 2.5 s")
        await settle()
        #expect(pasteboard.string() == "app copy at 2.5 s")
        #expect(pasteboard.restores.isEmpty)
    }

    /// D3: Verbula copies (or P1 closes) during the window → no restore over it.
    @Test func stopObservingEndsTheWindowWithoutRestoring() async {
        pasteboard.copyText("previous")
        let read = Task { await reader.read(from: safari) }
        await advance(.milliseconds(300))
        #expect(await read.value == .empty)
        reader.stopObserving()
        #expect(!reader.isReading)
        pasteboard.copyText("Verbula's translation")
        await settle()
        #expect(pasteboard.string() == "Verbula's translation")
        #expect(pasteboard.restores.isEmpty)
    }

    /// D3: another app comes to the front during the window → observation ends.
    @Test func frontmostChangeEndsTheWindow() async {
        pasteboard.copyText("previous")
        let read = Task { await reader.read(from: safari) }
        await advance(.milliseconds(300))
        #expect(await read.value == .empty)
        front.frontmostPID = 888
        await advance(.milliseconds(10))
        #expect(await eventually { !reader.isReading })
        pasteboard.copyText("copy in the other app")
        await settle()
        #expect(pasteboard.restores.isEmpty)
    }

    // MARK: Criterion 6: nothing selected

    @Test func nothingSelectedIsEmptyAfterTheWait() async {
        let read = Task { await reader.read(from: safari) }
        await advance(.milliseconds(300))
        #expect(await read.value == .empty)
    }

    @Test func copiedWhitespaceIsEmpty() async {
        appCopiesOnCommandC("  \n")
        #expect(await reader.read(from: safari) == .empty)
    }

    // MARK: Criterion 37: concealed pasteboard

    /// 1Password secret on the pasteboard + ⌃⌥S in Slack (AX fails) → empty, `changeCount` unchanged.
    @Test func concealedPasteboardIsNeverTouched() async {
        pasteboard.write([PasteboardItemSnapshot(entries: [
            .init(type: "public.utf8-plain-text", data: Data("s3cret".utf8)),
            .init(type: "org.nspasteboard.ConcealedType", data: Data()),
        ])])
        let before = pasteboard.changeCount
        #expect(await reader.read(from: SourceApp(pid: 501, name: "Slack")) == .empty)
        #expect(events.posted.isEmpty)
        #expect(pasteboard.changeCount == before)
    }

    // MARK: Criterion 38: reentrancy

    @Test func secondTriggerDuringAReadIsIgnored() async {
        let first = Task { await reader.read(from: safari) }
        #expect(await eventually { events.posted.count == 2 })
        #expect(await reader.read(from: safari) == .ignored)
        await advance(.milliseconds(300))
        #expect(await first.value == .empty)
        // Still inside the 2 s window.
        #expect(await reader.read(from: safari) == .ignored)
        await advance(.seconds(2))
        #expect(await eventually { !reader.isReading })
        ax.answer = .text("again")
        #expect(await reader.read(from: safari) == .text("again"))
        #expect(events.posted.count == 2)
    }

    // MARK: Criterion 39: AX off the main thread, 0.25 s timeout

    @Test func accessibilityRunsOffTheMainThreadWithTheShortTimeout() async {
        ax.answer = .text("hello")
        _ = await reader.read(from: safari)
        #expect(ax.calls.count == 1)
        #expect(ax.calls.first?.pid == 501)
        #expect(ax.calls.first?.timeout == 0.25)
        #expect(ax.calls.first?.onMainThread == false)
    }
}
