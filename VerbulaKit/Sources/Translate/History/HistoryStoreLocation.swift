import Foundation
import SwiftData

/// Doors 5 and 6 (AD-008): the history store lives at an explicit URL, never SwiftData's default.
/// Release: `~/Library/Application Support/Verbula/Verbula.store`;
/// Debug (bundle `io.github.gabrielphilipes.verbula.dev`): `~/Library/Application Support/Verbula Dev/Verbula.store`.
public enum HistoryStoreLocation {
    public static let fileName = "Verbula.store"

    /// "Verbula Dev" for the Debug bundle (id ending in `.dev`), "Verbula" otherwise.
    public static func folderName(bundleIdentifier: String?) -> String {
        (bundleIdentifier ?? "").hasSuffix(".dev") ? "Verbula Dev" : "Verbula"
    }

    /// `<home>/Library/Application Support/<folder>/Verbula.store`.
    public static func storeURL(home: URL, bundleIdentifier: String?) -> URL {
        home
            .appending(path: "Library", directoryHint: .isDirectory)
            .appending(path: "Application Support", directoryHint: .isDirectory)
            .appending(path: folderName(bundleIdentifier: bundleIdentifier), directoryHint: .isDirectory)
            .appending(path: fileName, directoryHint: .notDirectory)
    }

    /// Opens (or creates) the store at `url` through `VerbulaMigrationPlan`, creating the folder if missing.
    public static func makeContainer(url: URL) throws -> ModelContainer {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        return try ModelContainer(
            for: Schema(versionedSchema: CurrentSchema.self),
            migrationPlan: VerbulaMigrationPlan.self,
            configurations: ModelConfiguration(url: url)
        )
    }

    /// In-memory container with the same schema and plan (tests, or when the store cannot be opened).
    public static func makeInMemoryContainer() throws -> ModelContainer {
        try ModelContainer(
            for: Schema(versionedSchema: CurrentSchema.self),
            migrationPlan: VerbulaMigrationPlan.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }
}
