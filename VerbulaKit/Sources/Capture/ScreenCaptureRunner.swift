import Foundation

/// Runs the system `screencapture` tool. Tests inject a fake that writes (or does not write) the file.
public protocol ScreenCaptureRunning: Sendable {
    /// Runs `screencapture` with `arguments` and returns its exit status once it finishes.
    func run(_ arguments: [String]) async throws -> Int32
}

/// `/usr/sbin/screencapture` through `Process`. Waits without blocking a thread.
public struct SystemScreenCaptureRunner: ScreenCaptureRunning {
    public static let executable = URL(fileURLWithPath: "/usr/sbin/screencapture")

    public init() {}

    public func run(_ arguments: [String]) async throws -> Int32 {
        let process = Process()
        process.executableURL = Self.executable
        process.arguments = arguments
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Int32, any Error>) in
                process.terminationHandler = { finished in
                    continuation.resume(returning: finished.terminationStatus)
                }
                do {
                    try process.run()
                } catch {
                    process.terminationHandler = nil
                    continuation.resume(throwing: error)
                }
            }
        } onCancel: {
            if process.isRunning { process.terminate() }
        }
    }
}
