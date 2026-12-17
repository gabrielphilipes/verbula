import Capabilities
import Foundation
import Observation
import Translation

/// Apple implementation of `TranslationProvider` (AD-009): it never stores a `TranslationSession`.
/// `translate` queues the request and changes `configuration` (new direction) or invalidates it;
/// the visible P1 view runs `.translationTask(provider.configuration) { session in await provider.run(with: session) }`,
/// which translates every pending request with the closure's session and resumes the callers.
@MainActor @Observable
public final class AppleTranslationProvider: TranslationProvider {
    /// Bound to `.translationTask(_:action:)` in the P1 view.
    public private(set) var configuration: TranslationSession.Configuration?

    private struct PendingRequest {
        let text: String
        let direction: TranslationDirection
        let continuation: CheckedContinuation<String, any Error>
    }

    /// A model download asked with "Baixar" (criterion 17).
    private struct PendingPreparation {
        let direction: TranslationDirection
        let continuation: CheckedContinuation<Void, any Error>
    }

    @ObservationIgnored private var pending: [PendingRequest] = []
    @ObservationIgnored private var pendingPreparations: [PendingPreparation] = []

    public init() {}

    public func translate(_ text: String, direction: TranslationDirection) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            pending.append(PendingRequest(text: text, direction: direction, continuation: continuation))
            requestRun(for: direction)
        }
    }

    /// Queues `prepareTranslation()`; like `translate`, it runs inside the view's `.translationTask` (AD-009).
    public func prepareTranslation(for direction: TranslationDirection) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            pendingPreparations.append(PendingPreparation(direction: direction, continuation: continuation))
            requestRun(for: direction)
        }
    }

    /// Called only from inside the `.translationTask` closure; never keep `session` after returning.
    public func run(with session: TranslationSession) async {
        // Swift 6: `TranslationSession` is not Sendable and its async methods are nonisolated.
        // The session only lives in this call (AD-009), so handing it to them is safe.
        nonisolated(unsafe) let session = session
        guard let direction = sessionDirection(session) else { return }

        let preparations = pendingPreparations.filter { Self.same($0.direction, direction) }
        pendingPreparations.removeAll { Self.same($0.direction, direction) }
        for preparation in preparations {
            if Task.isCancelled {
                preparation.continuation.resume(throwing: CancellationError())
                continue
            }
            do {
                try await session.prepareTranslation()
                preparation.continuation.resume()
            } catch {
                preparation.continuation.resume(throwing: error)
            }
        }

        let batch = pending.filter { Self.same($0.direction, direction) }
        pending.removeAll { Self.same($0.direction, direction) }

        for request in batch {
            if Task.isCancelled {
                request.continuation.resume(throwing: CancellationError())
                continue
            }
            do {
                let response = try await session.translate(request.text)
                request.continuation.resume(returning: response.targetText)
            } catch {
                request.continuation.resume(throwing: error)
            }
        }

        // Requests queued for another direction while this run was busy get their own run.
        if let next = pendingPreparations.first?.direction ?? pending.first?.direction,
           !Self.matches(configuration, next) {
            configuration = Self.configuration(for: next)
        }
    }

    /// The panel closed: fail every pending request with `CancellationError`.
    public func cancelPending() {
        let requests = pending
        pending.removeAll()
        for request in requests {
            request.continuation.resume(throwing: CancellationError())
        }
        let preparations = pendingPreparations
        pendingPreparations.removeAll()
        for preparation in preparations {
            preparation.continuation.resume(throwing: CancellationError())
        }
    }

    // MARK: - Helpers

    /// A new direction gets a new configuration; the same direction invalidates the current one,
    /// so the view's `.translationTask` runs again with a fresh session.
    private func requestRun(for direction: TranslationDirection) {
        if Self.matches(configuration, direction) {
            configuration?.invalidate()
        } else {
            configuration = Self.configuration(for: direction)
        }
    }

    private func sessionDirection(_ session: TranslationSession) -> TranslationDirection? {
        if let source = session.sourceLanguage, let target = session.targetLanguage {
            return TranslationDirection(source: source, target: target)
        }
        if let source = configuration?.source, let target = configuration?.target {
            return TranslationDirection(source: source, target: target)
        }
        return nil
    }

    private static func configuration(for direction: TranslationDirection) -> TranslationSession.Configuration {
        TranslationSession.Configuration(source: direction.source, target: direction.target)
    }

    private static func matches(_ configuration: TranslationSession.Configuration?, _ direction: TranslationDirection) -> Bool {
        guard let source = configuration?.source, let target = configuration?.target else { return false }
        return same(TranslationDirection(source: source, target: target), direction)
    }

    /// Compares languages by their maximal identifier, so "pt-BR" and "pt-Latn-BR" are the same.
    private static func same(_ a: TranslationDirection, _ b: TranslationDirection) -> Bool {
        a.source.maximalIdentifier == b.source.maximalIdentifier
            && a.target.maximalIdentifier == b.target.maximalIdentifier
    }
}
