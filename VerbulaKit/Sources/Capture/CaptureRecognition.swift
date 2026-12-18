import Capabilities
import CoreGraphics
import Foundation
import Observation

/// What the P4 shows while and after the OCR runs (criteria 20, 22). The P4 view reads it; the image
/// is shown at once in every phase.
@MainActor
@Observable
public final class CaptureRecognition {
    public enum Phase: Equatable {
        /// No image yet.
        case idle
        /// OCR running. `showsSkeleton` turns true only after `skeletonDelay` (criterion 20: 300 ms);
        /// before that the P4 shows just the image.
        case recognizing(showsSkeleton: Bool)
        /// "Nenhum texto encontrado na área marcada." + "Capturar de novo" (criterion 22).
        case noText
        /// Recognized text, ready for `TranslationController` with origin `capture`.
        case text(OCRResult)
    }

    public private(set) var phase: Phase = .idle
    /// The capture, in memory only, until the P4 closes (criterion 23).
    public private(set) var image: CGImage?

    @ObservationIgnored private let recognizer: TextRecognizer
    /// Read at each recognition, so a capture after a pair change uses the new pair (1c criterion 35).
    @ObservationIgnored private let pair: @MainActor () -> LanguagePair
    @ObservationIgnored private let clock: any Clock<Duration>
    @ObservationIgnored private let skeletonDelay: Duration
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var skeletonTask: Task<Void, Never>?

    /// - Parameter pair: the active pair, read when each recognition starts.
    public init(
        recognizer: TextRecognizer,
        pair: @escaping @MainActor () -> LanguagePair,
        clock: any Clock<Duration> = ContinuousClock(),
        skeletonDelay: Duration = .milliseconds(300)
    ) {
        self.recognizer = recognizer
        self.pair = pair
        self.clock = clock
        self.skeletonDelay = skeletonDelay
    }

    /// A fixed pair.
    public convenience init(
        recognizer: TextRecognizer,
        pair: LanguagePair,
        clock: any Clock<Duration> = ContinuousClock(),
        skeletonDelay: Duration = .milliseconds(300)
    ) {
        self.init(recognizer: recognizer, pair: { pair }, clock: clock, skeletonDelay: skeletonDelay)
    }

    /// Shows `image` and recognizes it. A newer call (or `reset`) makes this one's result stale.
    public func recognize(_ image: CGImage) async {
        generation += 1
        let number = generation
        self.image = image
        phase = .recognizing(showsSkeleton: false)
        startSkeletonTimer(for: number)

        let outcome = await recognizer.recognize(image, pair: pair())
        guard number == generation else { return }
        skeletonTask?.cancel()
        skeletonTask = nil
        switch outcome {
        case .text(let result): phase = .text(result)
        case .noText: phase = .noText
        }
    }

    /// The capture itself failed (`screencapture` error or an unreadable image): there is no image,
    /// and the P4 shows "Nenhum texto encontrado" (criterion 22), the only failure state drawn.
    public func showNoText() {
        generation += 1
        skeletonTask?.cancel()
        skeletonTask = nil
        image = nil
        phase = .noText
    }

    /// The P4 closed or "Capturar de novo" started: drop the image and any result still on its way.
    public func reset() {
        generation += 1
        skeletonTask?.cancel()
        skeletonTask = nil
        image = nil
        phase = .idle
    }

    private func startSkeletonTimer(for number: Int) {
        skeletonTask?.cancel()
        let clock = clock
        let delay = skeletonDelay
        skeletonTask = Task { [weak self] in
            do { try await clock.sleep(for: delay) } catch { return }
            guard let self, !Task.isCancelled, self.generation == number,
                  self.phase == .recognizing(showsSkeleton: false)
            else { return }
            self.phase = .recognizing(showsSkeleton: true)
        }
    }
}
