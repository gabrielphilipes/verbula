import Capabilities
import Foundation
import Observation

/// State and rules of the P1 panel (criteria 3-8): debounce, paste, direction, stale-response guard,
/// loading indicator. The view only forwards events and renders the published state.
@MainActor @Observable
public final class TranslationController {
    public let pair: LanguagePair

    /// Text in the source field, as last reported by `textChanged`.
    public private(set) var sourceText: String = ""
    /// Direction used for the current text; `pair.fromStudy` before any text.
    public private(set) var direction: TranslationDirection
    /// Language detected for the current text, shown as "detectado: <idioma>"; `nil` while empty.
    public private(set) var detectedLanguage: Locale.Language?
    /// Translation of the current text; `nil` while empty, pending or failed.
    public private(set) var translation: String?
    /// True once a request has been pending longer than the indicator delay (criterion 5).
    public private(set) var showsIndicator: Bool = false
    /// True when the last request for the current text failed (criterion 18).
    public private(set) var failed: Bool = false

    @ObservationIgnored private let provider: any TranslationProvider
    @ObservationIgnored private let detector: any DirectionDetecting
    @ObservationIgnored private let debounce: Duration
    @ObservationIgnored private let indicatorDelay: Duration
    @ObservationIgnored private let clock: any Clock<Duration>

    /// Number of the latest request; any response carrying another number is stale (criterion 6).
    /// Also bumped when the text is cleared or the panel resets, so in-flight responses are dropped.
    @ObservationIgnored private var latestRequest = 0
    /// Number of the latest request while it has not resolved yet.
    @ObservationIgnored private var pendingRequest: Int?
    @ObservationIgnored private var debounceTask: Task<Void, Never>?
    @ObservationIgnored private var indicatorTask: Task<Void, Never>?

    public init(
        pair: LanguagePair,
        provider: any TranslationProvider,
        detector: any DirectionDetecting,
        debounce: Duration = .milliseconds(500),
        indicatorDelay: Duration = .milliseconds(300),
        clock: any Clock<Duration> = ContinuousClock()
    ) {
        self.pair = pair
        self.provider = provider
        self.detector = detector
        self.debounce = debounce
        self.indicatorDelay = indicatorDelay
        self.clock = clock
        self.direction = pair.fromStudy
    }

    /// The field changed. `pasted` = the change came from a paste (translate now, no debounce).
    public func textChanged(_ text: String, pasted: Bool) {
        sourceText = text
        debounceTask?.cancel()
        debounceTask = nil

        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            // Criterion 8: empty field clears the result and sends nothing.
            dropInFlight()
            translation = nil
            detectedLanguage = nil
            failed = false
            return
        }

        if pasted {
            sendRequest()
        } else {
            let clock = clock
            let debounce = debounce
            debounceTask = Task { [weak self] in
                do { try await clock.sleep(for: debounce) } catch { return }
                guard !Task.isCancelled else { return }
                self?.sendRequest()
            }
        }
    }

    /// The panel closed: cancel pending work and clear the state.
    public func reset() {
        debounceTask?.cancel()
        debounceTask = nil
        dropInFlight()
        sourceText = ""
        direction = pair.fromStudy
        detectedLanguage = nil
        translation = nil
        failed = false
    }

    // MARK: - Requests

    private func sendRequest() {
        debounceTask = nil
        let text = sourceText
        guard let direction = detector.direction(for: text, in: pair) else { return }
        self.direction = direction
        detectedLanguage = direction.source

        latestRequest += 1
        let number = latestRequest
        pendingRequest = number
        if !showsIndicator { startIndicatorTimer(for: number) }

        let provider = provider
        Task { [weak self] in
            let result: Result<String, any Error>
            do {
                result = .success(try await provider.translate(text, direction: direction))
            } catch {
                result = .failure(error)
            }
            self?.finish(number, with: result)
        }
    }

    private func finish(_ number: Int, with result: Result<String, any Error>) {
        // Must never "Stale translation": only the latest request may change the state.
        guard number == latestRequest else { return }
        pendingRequest = nil
        stopIndicator()
        switch result {
        case .success(let text):
            translation = text
            failed = false
        case .failure(let error):
            if error is CancellationError { return }
            translation = nil
            failed = true
        }
    }

    /// Forgets any request in flight: its response will be dropped as stale.
    private func dropInFlight() {
        latestRequest += 1
        pendingRequest = nil
        stopIndicator()
    }

    // MARK: - Indicator (criterion 5)

    private func startIndicatorTimer(for number: Int) {
        indicatorTask?.cancel()
        let clock = clock
        let delay = indicatorDelay
        indicatorTask = Task { [weak self] in
            do { try await clock.sleep(for: delay) } catch { return }
            guard !Task.isCancelled, let self, self.pendingRequest == number else { return }
            self.showsIndicator = true
        }
    }

    private func stopIndicator() {
        indicatorTask?.cancel()
        indicatorTask = nil
        showsIndicator = false
    }
}
