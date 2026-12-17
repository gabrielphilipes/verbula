import AVFoundation
import Observation
import Translate

/// "Ouvir tradução" and the source speaker icon (criterion 15): speaks with the default voice of the language
/// and stops when the same control is clicked again while speaking.
@MainActor @Observable
final class SpeechController {
    /// Which control is speaking now; `nil` when silent.
    enum Speaker: Hashable {
        case listenButton
        case sourceIcon
    }

    private(set) var speaking: Speaker?

    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private var delegate: Delegate?
    @ObservationIgnored private var utterance: ObjectIdentifier?

    init() {
        let delegate = Delegate { [weak self] id in self?.finished(id) }
        synthesizer.delegate = delegate
        self.delegate = delegate
    }

    /// Speaks `request` for `speaker`; the same speaker while speaking stops instead.
    func toggle(_ request: SpeechRequest, for speaker: Speaker) {
        let wasSpeaking = speaking
        stop()
        guard wasSpeaking != speaker else { return }

        let utterance = AVSpeechUtterance(string: request.text)
        utterance.voice = AVSpeechSynthesisVoice(language: request.voiceLanguage)
        self.utterance = ObjectIdentifier(utterance)
        speaking = speaker
        synthesizer.speak(utterance)
    }

    func stop() {
        utterance = nil
        speaking = nil
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
    }

    private func finished(_ id: ObjectIdentifier) {
        guard id == utterance else { return }
        utterance = nil
        speaking = nil
    }

    /// AVSpeechSynthesizer calls its delegate off the main actor.
    private final class Delegate: NSObject, AVSpeechSynthesizerDelegate, Sendable {
        let onFinish: @MainActor @Sendable (ObjectIdentifier) -> Void

        init(onFinish: @escaping @MainActor @Sendable (ObjectIdentifier) -> Void) {
            self.onFinish = onFinish
        }

        func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
            let id = ObjectIdentifier(utterance)
            Task { @MainActor in onFinish(id) }
        }

        func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
            let id = ObjectIdentifier(utterance)
            Task { @MainActor in onFinish(id) }
        }
    }
}
