import Foundation

/// Reads the text selected in the app that was in front at the gesture (Shape 3; criteria 3-6,
/// 37-39). Only `Triggers` calls it (AD-020, criterion 8).
///
/// 1. Accessibility first (`kAXSelectedTextAttribute`), off the main thread with a 0.25 s timeout.
/// 2. Without text: unless the pasteboard holds a concealed item (a password), and only if the same
///    app is still in front, a ⌘C goes to that app's pid. The reader waits up to 300 ms for the
///    `changeCount` to change, reads the text and restores the previous pasteboard.
/// 3. A copy that arrives later, within 2 s more, is discarded: the previous pasteboard is restored.
///    That observation stops early when Verbula writes to the pasteboard, P1 closes
///    (`stopObserving()`) or another app comes to the front (D3).
///
/// While a read runs (from the gesture to the end of the 2 s window), a new one is ignored (criterion 38).
@MainActor
public final class SelectionReader {
    public enum Outcome: Sendable, Equatable {
        /// Selected text: P1 opens with it.
        case text(String)
        /// Nothing selected or nothing readable: P1 opens empty.
        case empty
        /// Another read is still running: the gesture does nothing.
        case ignored
    }

    /// Password managers mark copied secrets with it (nspasteboard.org).
    public nonisolated static let concealedType = "org.nspasteboard.ConcealedType"
    /// Clipboard managers skip items with it (nspasteboard.org); added to the restore write (D4).
    public nonisolated static let transientType = "org.nspasteboard.TransientType"
    /// AX messaging timeout, in seconds (criterion 39).
    public nonisolated static let accessibilityTimeout: Float = 0.25
    /// How long the copy may take before P1 opens empty (criterion 5).
    public nonisolated static let copyWait: Duration = .milliseconds(300)
    /// How long a late copy is still watched for after `copyWait` (criterion 5).
    public nonisolated static let lateCopyWindow: Duration = .seconds(2)
    /// How often the pasteboard is polled (`NSPasteboard` posts no change notification).
    public nonisolated static let pollInterval: Duration = .milliseconds(10)

    private let accessibility: any AccessibilityTextReading
    private let events: any KeyEventPosting
    private let pasteboard: any PasteboardAccess
    private let frontmost: any FrontmostAppProviding
    private let clock: any Clock<Duration>

    /// True from the gesture until the read and its late-copy window are over (criterion 38).
    public private(set) var isReading = false
    private var lateCopyTask: Task<Void, Never>?

    public init(
        accessibility: any AccessibilityTextReading,
        events: any KeyEventPosting,
        pasteboard: any PasteboardAccess,
        frontmost: any FrontmostAppProviding,
        clock: any Clock<Duration> = ContinuousClock()
    ) {
        self.accessibility = accessibility
        self.events = events
        self.pasteboard = pasteboard
        self.frontmost = frontmost
        self.clock = clock
    }

    /// Reads the selection of `app` (the app in front at the gesture; `nil` when Verbula itself was
    /// in front or no app was). Returns after at most AX + 300 ms; a late copy is handled afterwards.
    public func read(from app: SourceApp?) async -> Outcome {
        guard !isReading else { return .ignored }
        guard let app else { return .empty }
        isReading = true

        // 1. Accessibility, off the main thread (criterion 39).
        let accessibility = accessibility
        let timeout = Self.accessibilityTimeout
        let pid = app.pid
        let axResult = await Task.detached(priority: .userInitiated) {
            accessibility.selectedText(pid: pid, messagingTimeout: timeout)
        }.value
        if case .text(let text) = axResult, Self.hasText(text) {
            isReading = false
            return .text(text)
        }

        // 2. ⌘C, never over a concealed item (criterion 37) and never to another app (criterion 4).
        guard !pasteboard.types.contains(Self.concealedType), frontmost.frontmostPID == app.pid else {
            isReading = false
            return .empty
        }
        let previous = pasteboard.snapshot()
        let startCount = pasteboard.changeCount
        for stroke in KeyStroke.commandC {
            events.post(stroke, to: app.pid)
        }

        var waited: Duration = .zero
        while pasteboard.changeCount == startCount, waited < Self.copyWait {
            do { try await clock.sleep(for: Self.pollInterval) } catch { break }
            waited += Self.pollInterval
        }

        if pasteboard.changeCount != startCount {
            let copied = pasteboard.string()
            pasteboard.restore(previous, addingType: Self.transientType)
            isReading = false
            guard let copied, Self.hasText(copied) else { return .empty }
            return .text(copied)
        }

        // 3. No copy in 300 ms: P1 opens empty; a copy that still arrives is undone.
        watchLateCopy(from: app, startCount: startCount, restoring: previous)
        return .empty
    }

    /// Ends the late-copy window now, without restoring: Verbula wrote to the pasteboard or P1 closed (D3).
    public func stopObserving() {
        guard let lateCopyTask else { return }
        lateCopyTask.cancel()
        self.lateCopyTask = nil
        isReading = false
    }

    private func watchLateCopy(from app: SourceApp, startCount: Int, restoring previous: PasteboardSnapshot) {
        let clock = clock
        lateCopyTask = Task { [weak self] in
            var waited: Duration = .zero
            while waited < Self.lateCopyWindow {
                do { try await clock.sleep(for: Self.pollInterval) } catch { return }
                waited += Self.pollInterval
                guard let self, !Task.isCancelled else { return }
                if self.frontmost.frontmostPID != app.pid { break }
                if self.pasteboard.changeCount != startCount {
                    self.pasteboard.restore(previous, addingType: Self.transientType)
                    break
                }
            }
            guard let self, !Task.isCancelled else { return }
            self.lateCopyTask = nil
            self.isReading = false
        }
    }

    private static func hasText(_ text: String) -> Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
