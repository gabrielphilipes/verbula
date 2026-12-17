import AVFoundation

/// "Ouvir" of J4: speaks a text with the system's default voice for its language; a second click
/// while speaking stops. Separate from P1's speech on purpose (kept minimal).
@MainActor
final class HistorySpeaker {
    private let synthesizer = AVSpeechSynthesizer()

    func toggle(_ text: String, language: Locale.Language) {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
            return
        }
        let utterance = AVSpeechUtterance(string: text)
        let code = language.languageCode?.identifier ?? language.minimalIdentifier
        utterance.voice = AVSpeechSynthesisVoice(language: code)
        synthesizer.speak(utterance)
    }
}
