import Capabilities
import Foundation
import Synchronization
@testable import Translate

/// A clock that only moves when the test calls `advance(by:)`.
final class TestClock: Clock, Sendable {
    struct Instant: InstantProtocol {
        let offset: Duration
        func advanced(by duration: Duration) -> Instant { Instant(offset: offset + duration) }
        func duration(to other: Instant) -> Duration { other.offset - offset }
        static func < (lhs: Instant, rhs: Instant) -> Bool { lhs.offset < rhs.offset }
    }

    private struct Sleeper {
        let id: UUID
        let deadline: Instant
        let continuation: CheckedContinuation<Void, any Error>
    }

    private struct State {
        var now = Instant(offset: .zero)
        var sleepers: [Sleeper] = []
        var cancelled: Set<UUID> = []
    }

    private let state = Mutex(State())

    var now: Instant { state.withLock { $0.now } }
    var minimumResolution: Duration { .zero }
    var sleeperCount: Int { state.withLock { $0.sleepers.count } }

    func sleep(until deadline: Instant, tolerance: Duration?) async throws {
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                let resumeNow: Result<Void, any Error>? = state.withLock { state in
                    if state.cancelled.remove(id) != nil { return .failure(CancellationError()) }
                    if deadline <= state.now { return .success(()) }
                    state.sleepers.append(Sleeper(id: id, deadline: deadline, continuation: continuation))
                    return nil
                }
                if let resumeNow { continuation.resume(with: resumeNow) }
            }
        } onCancel: {
            let sleeper: Sleeper? = state.withLock { state in
                if let index = state.sleepers.firstIndex(where: { $0.id == id }) {
                    return state.sleepers.remove(at: index)
                }
                state.cancelled.insert(id)
                return nil
            }
            sleeper?.continuation.resume(throwing: CancellationError())
        }
    }

    func advance(by duration: Duration) {
        let due: [Sleeper] = state.withLock { state in
            state.now = state.now.advanced(by: duration)
            let now = state.now
            let due = state.sleepers.filter { $0.deadline <= now }
            state.sleepers.removeAll { $0.deadline <= now }
            return due
        }
        for sleeper in due { sleeper.continuation.resume() }
    }
}

/// A provider whose answers the test releases one by one, in any order.
@MainActor
final class FakeProvider: TranslationProvider {
    struct Call {
        let text: String
        let direction: TranslationDirection
    }

    private(set) var calls: [Call] = []
    private var continuations: [CheckedContinuation<String, any Error>?] = []

    func translate(_ text: String, direction: TranslationDirection) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            calls.append(Call(text: text, direction: direction))
            continuations.append(continuation)
        }
    }

    func respond(_ index: Int, with result: Result<String, any Error>) {
        let continuation = continuations[index]
        continuations[index] = nil
        continuation?.resume(with: result)
    }
}

struct FakeError: Error {}

let ptBR = Locale.Language(identifier: "pt-BR")
let english = Locale.Language(identifier: "en")
/// Portuguese speaker studying English (AD-006).
let pair = LanguagePair(native: ptBR, study: english)

/// Waits (real time, up to ~2 s) until `condition` holds; lets queued tasks run.
@MainActor
func eventually(_ condition: () -> Bool) async -> Bool {
    for _ in 0..<2000 {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(1))
    }
    return condition()
}

/// Gives queued tasks time to run before asserting that something did *not* happen.
@MainActor
func settle() async {
    for _ in 0..<20 {
        await Task.yield()
        try? await Task.sleep(for: .milliseconds(1))
    }
}
