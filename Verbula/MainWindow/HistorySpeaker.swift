import AVFoundation
import Capabilities
import Observation

/// "Ouvir" of J4: speaks a text with the system's default voice for its language; a second click
/// on the same button while speaking stops, a click on another button switches to its text.
/// `speakingKey` tells the buttons which one shows "Parar". Separate from P1's speech on purpose.
@MainActor @Observable
final class HistorySpeaker {
    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private let capabilities: LanguageCapabilities
    @ObservationIgnored private let delegate = Delegate()
    /// Which button started the current utterance; `nil` when nothing is speaking.
    private(set) var speakingKey: String?

    init(capabilities: LanguageCapabilities = .system) {
        self.capabilities = capabilities
        synthesizer.delegate = delegate
        delegate.onEnd = { [weak self] id in
            guard let self, let current = self.currentUtterance, ObjectIdentifier(current) == id else { return }
            self.speakingKey = nil
        }
    }

    @ObservationIgnored private var currentUtterance: AVSpeechUtterance?

    /// False when no installed voice speaks `language`: the button that would speak it is hidden.
    func canSpeak(_ language: Locale.Language) -> Bool {
        capabilities.hasVoice(for: language)
    }

    func isSpeaking(_ key: String) -> Bool { speakingKey == key }

    func toggle(_ text: String, language: Locale.Language, key: String) {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
            if speakingKey == key {
                speakingKey = nil
                currentUtterance = nil
                return
            }
        }
        let utterance = AVSpeechUtterance(string: text)
        let code = capabilities.voiceLanguage(for: language)
            ?? language.languageCode?.identifier
            ?? language.minimalIdentifier
        utterance.voice = AVSpeechSynthesisVoice(language: code)
        speakingKey = key
        currentUtterance = utterance
        synthesizer.speak(utterance)
    }

    /// Stops any speech, e.g. when another record is selected.
    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
        speakingKey = nil
        currentUtterance = nil
    }

    private final class Delegate: NSObject, AVSpeechSynthesizerDelegate, @unchecked Sendable {
        @MainActor var onEnd: ((ObjectIdentifier) -> Void)?

        nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
            let id = ObjectIdentifier(utterance)
            Task { @MainActor in self.onEnd?(id) }
        }

        nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
            let id = ObjectIdentifier(utterance)
            Task { @MainActor in self.onEnd?(id) }
        }
    }
}
