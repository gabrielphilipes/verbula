import CoreGraphics
import Foundation
import ImageIO
import os

/// How a capture ended (criteria 16, 23, 36).
public enum CaptureOutcome: Sendable {
    /// Esc: `screencapture` exited 0 without a file or a pasteboard image. Show nothing (criterion 16).
    case cancelled
    /// The marked area, in memory only; no file is left on disk (criterion 23).
    case captured(CGImage, source: CaptureSource)
    /// Another capture is still running; this request was ignored.
    case alreadyCapturing
    /// `screencapture` could not run, exited with an error, or wrote an image that cannot be read.
    case failed(CaptureError)
}

/// Where the captured image came from.
public enum CaptureSource: Sendable, Equatable {
    /// The temporary file, read and deleted.
    case file
    /// The pasteboard (⌃ held while marking the area); the previous contents were restored (D6).
    case pasteboard
}

public enum CaptureError: Error, Sendable {
    /// `screencapture` could not be launched.
    case launch(any Error)
    /// `screencapture` exited with a non-zero status and produced no image.
    case exitStatus(Int32)
    /// The file or pasteboard data is not an image ImageIO can decode.
    case unreadableImage
}

/// Runs `screencapture -i -x` and turns its result into an image in memory. The image file lives only
/// at `<temporaryDirectory>/Verbula-capture/<UUID>.png` and is deleted on every path (Must never
/// "Captura fica no disco", criteria 23, 24). Only `Triggers` calls it (AD-020, criterion 8).
@MainActor
public final class CaptureFlow {
    /// Returns true while ⌃, ⌥ or ⌘ is held down.
    public typealias ModifiersHeld = @Sendable () -> Bool

    /// The folder every capture file goes to.
    public nonisolated let folder: URL

    private let runner: any ScreenCaptureRunning
    private let pasteboard: any CapturePasteboard
    private let modifiersHeld: ModifiersHeld
    private let clock: any Clock<Duration>
    private let modifierTimeout: Duration
    private let modifierPollInterval: Duration
    private var isCapturing = false

    private static let logger = Logger(subsystem: "io.github.gabrielphilipes.verbula", category: "capture")

    /// - Parameters:
    ///   - temporaryDirectory: base of the capture folder (system: `FileManager.default.temporaryDirectory`).
    ///   - modifierTimeout: longest wait for ⌃⌥⌘ to be released before launching (criterion 36: 1 s).
    public init(
        runner: any ScreenCaptureRunning = SystemScreenCaptureRunner(),
        pasteboard: any CapturePasteboard,
        modifiersHeld: @escaping ModifiersHeld = CaptureFlow.systemModifiersHeld,
        clock: any Clock<Duration> = ContinuousClock(),
        temporaryDirectory: URL = FileManager.default.temporaryDirectory,
        modifierTimeout: Duration = .seconds(1),
        modifierPollInterval: Duration = .milliseconds(20)
    ) {
        self.runner = runner
        self.pasteboard = pasteboard
        self.modifiersHeld = modifiersHeld
        self.clock = clock
        self.folder = temporaryDirectory.appendingPathComponent("Verbula-capture", isDirectory: true)
        self.modifierTimeout = modifierTimeout
        self.modifierPollInterval = modifierPollInterval
    }

    /// ⌃, ⌥ or ⌘ held right now, from the combined session state (no Accessibility needed).
    public static let systemModifiersHeld: ModifiersHeld = {
        !CGEventSource.flagsState(.combinedSessionState)
            .intersection([.maskControl, .maskAlternate, .maskCommand])
            .isEmpty
    }

    /// Waits for ⌃⌥⌘ to be released, runs the system area selection and returns the image in memory.
    /// The caller hides the panel before calling (criterion 15).
    public func capture() async -> CaptureOutcome {
        guard !isCapturing else { return .alreadyCapturing }
        isCapturing = true
        defer { isCapturing = false }

        await waitForModifierRelease()

        let fileManager = FileManager.default
        let file = folder.appendingPathComponent("\(UUID().uuidString).png")
        // Every path below - Esc, success, unreadable image, launch error - ends with the file gone.
        defer { try? fileManager.removeItem(at: file) }

        let before = pasteboard.changeCount
        let previous = pasteboard.snapshot()

        let status: Int32
        do {
            try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
            status = try await runner.run(["-i", "-x", file.path])
        } catch {
            Self.logger.error("screencapture failed to launch: \(error, privacy: .public)")
            return .failed(.launch(error))
        }

        if fileManager.fileExists(atPath: file.path) {
            guard let data = fileManager.contents(atPath: file.path), let image = Self.decode(data) else {
                Self.logger.error("capture file is not a readable image")
                return .failed(.unreadableImage)
            }
            return .captured(image, source: .file)
        }

        // ⌃ held while marking: the image went to the pasteboard (criterion 36, D6).
        if pasteboard.changeCount != before, let data = pasteboard.imageData() {
            pasteboard.restore(previous)
            guard let image = Self.decode(data) else {
                Self.logger.error("pasteboard capture is not a readable image")
                return .failed(.unreadableImage)
            }
            return .captured(image, source: .pasteboard)
        }

        guard status == 0 else {
            Self.logger.error("screencapture exited with status \(status, privacy: .public)")
            return .failed(.exitStatus(status))
        }
        return .cancelled
    }

    /// Deletes everything left in the capture folder (criterion 24). Run when the app opens.
    public nonisolated func sweep() {
        let fileManager = FileManager.default
        guard let leftovers = try? fileManager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else {
            return
        }
        for url in leftovers {
            try? fileManager.removeItem(at: url)
        }
    }

    /// Criterion 36: `screencapture -i` reads ⌃ while the area is marked, so the shortcut's own ⌃⌥ (and
    /// ⌘) must be up before it starts. Gives up after `modifierTimeout` and launches anyway.
    private func waitForModifierRelease() async {
        var waited: Duration = .zero
        while modifiersHeld(), waited < modifierTimeout {
            do { try await clock.sleep(for: modifierPollInterval) } catch { return }
            waited += modifierPollInterval
        }
    }

    /// Decodes fully into memory, so the image does not depend on the file that is about to go.
    nonisolated static func decode(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0
        else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
    }
}
