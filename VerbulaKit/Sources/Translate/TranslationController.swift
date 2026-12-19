import Capabilities
import Foundation
import Observation
import os

/// State and rules of the P1 panel (criteria 3-8, 11, 17, 18): debounce, paste, direction (detected or
/// chosen), stale-response guard, loading indicator, pair status and model download.
/// The view only forwards events and renders the published state.
@MainActor @Observable
public final class TranslationController {
    /// The active pair (AD-056). Changes only through `setPair(_:)`.
    public private(set) var pair: LanguagePair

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
    /// True when the pair's models are not on this Mac (status `supported`, criterion 17).
    public private(set) var modelMissing: Bool = false
    /// True when the system cannot translate the direction: the translation section hides.
    public private(set) var pairUnsupported: Bool = false
    /// True while "Baixar" waits for the system download (criterion 17).
    public private(set) var isPreparingModels: Bool = false
    /// Source text the current `translation` belongs to; differs from `sourceText` while editing.
    internal private(set) var translatedSource: String?

    /// Translation status and voices per language (criteria 16, 17).
    public let capabilities: LanguageCapabilities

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
    /// Direction chosen with the segmented control or ⇄; wins over detection until the panel
    /// closes or the field becomes empty (criterion 11).
    @ObservationIgnored private var manualDirection: TranslationDirection?

    private static let logger = Logger(subsystem: "io.github.gabrielphilipes.verbula", category: "translate")

    // MARK: History (criterion 21)

    /// Called right before pasted text replaces a completed translation, with that translation.
    /// `HistoryRecorder` uses it to record the translation before it is lost.
    @ObservationIgnored public var onCompletedTranslationReplacedByPaste: (@MainActor (CompletedTranslation) -> Void)?
    /// Called by `setPair(_:)` before anything changes, while the translation of the old pair is
    /// still on screen; `HistoryRecorder` records it with the direction it was made in (criterion 33).
    @ObservationIgnored public var onWillChangePair: (@MainActor () -> Void)?
    /// Called by `setPair(_:)` after `onWillChangePair`, right before the panel state empties: the
    /// word card closes here, so nothing is saved in the new language (2a criterion 26).
    @ObservationIgnored public var onWillEmptyForNewPair: (@MainActor () -> Void)?
    /// Text and direction of the latest request, kept to describe its result.
    @ObservationIgnored private var latestInput: (text: String, direction: TranslationDirection)?
    /// Result of the latest successful request.
    @ObservationIgnored private var lastCompleted: CompletedTranslation?

    /// The translation P1 shows, if it finished for the text that is in the field now
    /// (ignoring leading and trailing whitespace); `nil` while empty, pending, failed or edited.
    public var completedTranslation: CompletedTranslation? {
        guard let lastCompleted, translation != nil,
              HistoryRule.normalized(lastCompleted.sourceText) == HistoryRule.normalized(sourceText)
        else { return nil }
        return lastCompleted
    }

    public init(
        pair: LanguagePair,
        provider: any TranslationProvider,
        detector: any DirectionDetecting,
        debounce: Duration = .milliseconds(500),
        indicatorDelay: Duration = .milliseconds(300),
        clock: any Clock<Duration> = ContinuousClock(),
        capabilities: LanguageCapabilities = .system
    ) {
        self.pair = pair
        self.provider = provider
        self.detector = detector
        self.debounce = debounce
        self.indicatorDelay = indicatorDelay
        self.clock = clock
        self.capabilities = capabilities
        self.direction = pair.fromStudy
    }

    /// The field changed. `pasted` = the change came from a paste (translate now, no debounce).
    public func textChanged(_ text: String, pasted: Bool) {
        if pasted, let completed = completedTranslation {
            onCompletedTranslationReplacedByPaste?(completed)
        }
        sourceText = text
        debounceTask?.cancel()
        debounceTask = nil

        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            // Criterion 8: empty field clears the result and sends nothing.
            // Criterion 11: an empty field also ends the manual direction choice.
            dropInFlight()
            manualDirection = nil
            translation = nil
            translatedSource = nil
            detectedLanguage = nil
            failed = false
            modelMissing = false
            pairUnsupported = false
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
        manualDirection = nil
        sourceText = ""
        direction = pair.fromStudy
        detectedLanguage = nil
        translation = nil
        translatedSource = nil
        failed = false
        modelMissing = false
        pairUnsupported = false
        isPreparingModels = false
        lastCompleted = nil
    }

    // MARK: - Active pair (1c criteria 33, 34)

    /// The active study language changed: records the completed translation (through
    /// `onWillChangePair`), then drops responses in flight, empties the panel state and uses `newPair`
    /// for the next translation and the model banner. The same pair does nothing.
    public func setPair(_ newPair: LanguagePair) {
        guard newPair != pair else { return }
        onWillChangePair?()
        onWillEmptyForNewPair?()
        pair = newPair
        reset()
    }

    // MARK: - Direction (criterion 11)

    /// The author picked a direction in the segmented control. It sticks until the panel closes or
    /// the field becomes empty; detection keeps updating "detectado" but never changes it.
    public func chooseDirection(_ newDirection: TranslationDirection) {
        guard newDirection == pair.fromStudy || newDirection == pair.fromNative else { return }
        manualDirection = newDirection
        guard newDirection != direction else { return }
        direction = newDirection
        // The shown translation is in the other language now.
        translation = nil
        translatedSource = nil
        failed = false
        guard Self.hasText(sourceText) else { return }
        debounceTask?.cancel()
        sendRequest()
    }

    /// ⇄: choose the opposite direction.
    public func swapDirection() {
        chooseDirection(direction == pair.fromStudy ? pair.fromNative : pair.fromStudy)
    }

    // MARK: - Model download (criterion 17)

    /// "Baixar": asks the system to download the models (`prepareTranslation()` inside the view's
    /// `.translationTask`, AD-009) and, when it returns, translates the text in the field.
    public func downloadModels() {
        guard modelMissing, !isPreparingModels else { return }
        isPreparingModels = true
        let direction = direction
        let provider = provider
        Task { [weak self] in
            do {
                try await provider.prepareTranslation(for: direction)
            } catch is CancellationError {
            } catch {
                Self.logger.error("prepareTranslation failed: \(String(describing: error), privacy: .public)")
            }
            guard let self, self.isPreparingModels else { return }
            self.isPreparingModels = false
            // Re-checks the pair status: still `supported` (download refused) keeps the "Baixar" state.
            if Self.hasText(self.sourceText) { self.sendRequest() }
        }
    }

    private static func hasText(_ text: String) -> Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    // MARK: - Requests

    private func sendRequest() {
        debounceTask = nil
        let text = sourceText
        guard let detected = detector.direction(for: text, in: pair) else { return }
        let direction = manualDirection ?? detected
        self.direction = direction
        detectedLanguage = detected.source

        latestRequest += 1
        let number = latestRequest
        pendingRequest = number
        latestInput = (text, direction)
        if !showsIndicator { startIndicatorTimer(for: number) }

        let provider = provider
        let capabilities = capabilities
        Task { [weak self] in
            // Criterion 17: only an installed pair is translated; `supported` shows "Baixar".
            let status = await capabilities.translationStatus(for: direction)
            guard let self, number == self.latestRequest else { return }
            guard status == .installed else {
                self.finish(number, status: status)
                return
            }
            let result: Result<String, any Error>
            do {
                result = .success(try await provider.translate(text, direction: direction))
            } catch {
                result = .failure(error)
            }
            self.finish(number, source: text, with: result)
        }
    }

    private func finish(_ number: Int, source: String, with result: Result<String, any Error>) {
        // Must never "Stale translation": only the latest request may change the state.
        guard number == latestRequest else { return }
        pendingRequest = nil
        stopIndicator()
        switch result {
        case .success(let text):
            translation = text
            translatedSource = source
            failed = false
            modelMissing = false
            pairUnsupported = false
            if let latestInput {
                lastCompleted = CompletedTranslation(
                    sourceText: latestInput.text, translatedText: text, direction: latestInput.direction
                )
            }
        case .failure(let error):
            if error is CancellationError { return }
            // Criterion 18: blank target, source kept, no message on screen; the error goes to the log.
            Self.logger.error("translation failed: \(String(describing: error), privacy: .public)")
            translation = nil
            translatedSource = nil
            failed = true
        }
    }

    /// The pair is not installed: models to download, or no translation at all.
    private func finish(_ number: Int, status: PairStatus) {
        guard number == latestRequest else { return }
        pendingRequest = nil
        stopIndicator()
        translation = nil
        translatedSource = nil
        failed = false
        modelMissing = status == .supported
        pairUnsupported = status == .unsupported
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
