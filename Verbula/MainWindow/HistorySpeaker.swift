import AVFoundation
import Capabilities

/// "Ouvir" of J4: speaks a text with the system's default voice for its language; a second click
/// on the same button while speaking stops, a click on another button switches to its text.
/// Separate from P1's speech on purpose (kept minimal).
@MainActor
final class HistorySpeaker {
    private let synthesizer = AVSpeechSynthesizer()
    private let capabilities: LanguageCapabilities
    /// Which button started the current utterance.
    private var speakingKey: String?

    init(capabilities: LanguageCapabilities = .system) {
        self.capabilities = capabilities
    }

    /// False when no installed voice speaks `language`: the button that would speak it is hidden.
    func canSpeak(_ language: Locale.Language) -> Bool {
        capabilities.hasVoice(for: language)
    }

    func toggle(_ text: String, language: Locale.Language, key: String = "toolbar") {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
            if speakingKey == key {
                speakingKey = nil
                return
            }
        }
        let utterance = AVSpeechUtterance(string: text)
        let code = capabilities.voiceLanguage(for: language)
            ?? language.languageCode?.identifier
            ?? language.minimalIdentifier
        utterance.voice = AVSpeechSynthesisVoice(language: code)
        speakingKey = key
        synthesizer.speak(utterance)
    }
}
