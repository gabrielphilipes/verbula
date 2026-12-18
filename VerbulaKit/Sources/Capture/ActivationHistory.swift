import Foundation

/// The last app that was active before Verbula (Q21): the J4-empty "Traduzir a seleção" button
/// reactivates it and reads its selection. Fed with every app activation while Verbula runs;
/// Verbula's own activations are ignored.
public struct ActivationHistory: Sendable, Equatable {
    public private(set) var lastOtherApp: SourceApp?
    private let ownPID: pid_t

    public init(ownPID: pid_t) {
        self.ownPID = ownPID
    }

    /// An app became active.
    public mutating func activated(_ app: SourceApp) {
        guard app.pid != ownPID else { return }
        lastOtherApp = app
    }

    /// The app that quit is forgotten, so the button never targets a dead process.
    public mutating func terminated(pid: pid_t) {
        if lastOtherApp?.pid == pid { lastOtherApp = nil }
    }

    /// The app to read from, or `nil` to open an empty P1 (no previous app known, Q21).
    public func previousApp(isRunning: (pid_t) -> Bool) -> SourceApp? {
        guard let lastOtherApp, isRunning(lastOtherApp.pid) else { return nil }
        return lastOtherApp
    }
}
