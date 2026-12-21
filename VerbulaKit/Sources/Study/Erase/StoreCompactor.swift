import Foundation
import SQLite3
import SwiftData
import os

/// Why a compaction did not finish (criterion 20b).
public struct StoreCompactionError: Error, Equatable, CustomStringConvertible {
    /// The SQLite result code.
    public let code: Int32
    public let message: String

    public var description: String { "SQLite \(code): \(message)" }
}

/// Phase 3b criterion 20b (H5, Q13, AD-135): after "Apagar todos os dados" the deleted text still
/// sits in the store's free pages and in its `-wal`. A `sqlite3` connection of its own (the system
/// library, no package) writes the journal back and rewrites the file without the free pages, with
/// the `ModelContainer` still open: `PRAGMA wal_checkpoint(TRUNCATE)`, `VACUUM`, then
/// `PRAGMA wal_checkpoint(TRUNCATE)` again for the pages `VACUUM` wrote to the journal.
///
/// A failed compaction never undoes the erase and shows no error line: `data.pendingCompaction`
/// stays `true` and the app runs it again at the next launch, before anything reads the store,
/// until it works.
public struct StoreCompactor: Sendable {
    /// `UserDefaults` key: a compaction is owed (criterion 20b).
    public static let pendingKey = "data.pendingCompaction"
    /// How long SQLite waits for SwiftData's connection to let go before giving up.
    public static let busyTimeoutMilliseconds: Int32 = 2000

    /// The store file; `nil` when the store is only in memory, so there is nothing to compact
    /// (Assumptions "Store só na memória").
    public let storeURL: URL?

    public init(storeURL: URL?) {
        self.storeURL = storeURL
    }

    /// The file of `container`'s persistent configuration, if any.
    public init(container: ModelContainer) {
        self.init(storeURL: container.configurations.first { !$0.isStoredInMemoryOnly }?.url)
    }

    /// Checkpoint, `VACUUM`, checkpoint. Does nothing without a file (in memory, or not created yet).
    /// Never creates the file. Blocks for up to `busyTimeoutMilliseconds` per step while the store is
    /// busy; call it off the main thread when the app is running.
    public func compact() throws {
        guard let storeURL, FileManager.default.fileExists(atPath: storeURL.path) else { return }
        var handle: OpaquePointer?
        let opened = sqlite3_open_v2(storeURL.path, &handle, SQLITE_OPEN_READWRITE | SQLITE_OPEN_NOMUTEX, nil)
        defer { sqlite3_close_v2(handle) }
        guard opened == SQLITE_OK, let db = handle else {
            throw Self.error(opened, handle)
        }
        sqlite3_busy_timeout(db, Self.busyTimeoutMilliseconds)
        try Self.checkpoint(db)
        try Self.execute("VACUUM;", db)
        try Self.checkpoint(db)
    }

    /// After the erase: compacts off the main thread; a failure sets `pendingKey`, a success clears it.
    /// Returns whether it compacted.
    @discardableResult
    @MainActor
    public func compactAfterErase(defaults: UserDefaults) async -> Bool {
        let compactor = self
        let succeeded = await Task.detached(priority: .userInitiated) { () -> Bool in
            do {
                try compactor.compact()
                return true
            } catch {
                Self.logger.error("Compacting the store failed: \(String(describing: error), privacy: .public)")
                return false
            }
        }.value
        record(succeeded, in: defaults)
        return succeeded
    }

    /// At launch, before anything reads the store: runs the compaction a failed one left owed, and
    /// clears the flag when it works. Returns whether one was owed and is now done.
    @discardableResult
    public func runPending(defaults: UserDefaults) -> Bool {
        guard defaults.bool(forKey: Self.pendingKey) else { return false }
        do {
            try compact()
        } catch {
            Self.logger.error("Compacting the store at launch failed: \(String(describing: error), privacy: .public)")
            return false
        }
        defaults.removeObject(forKey: Self.pendingKey)
        return true
    }

    private func record(_ succeeded: Bool, in defaults: UserDefaults) {
        if succeeded {
            defaults.removeObject(forKey: Self.pendingKey)
        } else {
            defaults.set(true, forKey: Self.pendingKey)
        }
    }

    // MARK: SQLite

    /// `PRAGMA wal_checkpoint(TRUNCATE)` answers one row `(busy, log, checkpointed)`; `busy = 1`
    /// means a reader kept it from finishing, so the journal may still hold deleted text.
    private static func checkpoint(_ db: OpaquePointer) throws {
        var statement: OpaquePointer?
        let prepared = sqlite3_prepare_v2(db, "PRAGMA wal_checkpoint(TRUNCATE);", -1, &statement, nil)
        defer { sqlite3_finalize(statement) }
        guard prepared == SQLITE_OK else { throw error(prepared, db) }
        let step = sqlite3_step(statement)
        guard step == SQLITE_ROW || step == SQLITE_DONE else { throw error(step, db) }
        if step == SQLITE_ROW, sqlite3_column_int(statement, 0) != 0 {
            throw StoreCompactionError(code: SQLITE_BUSY, message: "checkpoint blocked by a reader")
        }
    }

    private static func execute(_ sql: String, _ db: OpaquePointer) throws {
        let result = sqlite3_exec(db, sql, nil, nil, nil)
        guard result == SQLITE_OK else { throw error(result, db) }
    }

    private static func error(_ code: Int32, _ db: OpaquePointer?) -> StoreCompactionError {
        let message = db.flatMap { sqlite3_errmsg($0) }.map { String(cString: $0) } ?? String(cString: sqlite3_errstr(code))
        return StoreCompactionError(code: code, message: message)
    }

    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "io.github.gabrielphilipes.verbula",
        category: "data"
    )
}
