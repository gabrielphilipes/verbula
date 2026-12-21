import Foundation

/// The order of the reminder reschedules (criterion 39, H3): one at a time; a request that arrives
/// during a run waits for it to finish (remove and add) and then runs once with the queue of that
/// moment, so the last request always wins. Requests that arrive during the same run coalesce:
/// each run reads the state when it starts, so one more run covers them all.
///
/// The `ReminderScheduler` (app) calls `request()` on every trigger and starts a run when it
/// returns `true`; when a run ends it calls `finish()` and starts another when it returns `true`.
public struct ReminderRuns: Sendable, Equatable {
    public private(set) var isRunning = false
    public private(set) var hasPending = false

    public init() {}

    /// A reschedule was asked for. `true`: start a run now.
    public mutating func request() -> Bool {
        guard !isRunning else {
            hasPending = true
            return false
        }
        isRunning = true
        return true
    }

    /// The run ended. `true`: start another run now (a request arrived during this one).
    public mutating func finish() -> Bool {
        guard hasPending else {
            isRunning = false
            return false
        }
        hasPending = false
        return true
    }
}
