import AVFoundation
import Lexicon
import Observation
import os
import Translate

/// "Ouvir tradução" and the source speaker icon (criterion 15): speaks with the default voice of the language
/// and stops when the same control is clicked again while speaking.
@MainActor @Observable
final class SpeechController {
    /// Which control is speaking now; `nil` when silent.
    enum Speaker: Hashable {
        case listenButton
        case sourceIcon
        /// P2 "Ouvir" (2a criterion 7).
        case cardListen
        /// P2 "Lento": the same speech at 0.6×, same pitch (AD-061).
        case cardSlow
    }

    private(set) var speaking: Speaker?

    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private var delegate: Delegate?
    @ObservationIgnored private var utterance: ObjectIdentifier?
    /// "Lento": synthesizing and stretching, then playing the stretched buffer.
    @ObservationIgnored private var slowTask: Task<Void, Never>?
    @ObservationIgnored private var slowEngine: AVAudioEngine?
    /// Bumped by every start and stop, so a late slow playback or its end is ignored.
    @ObservationIgnored private var slowGeneration = 0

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

    /// "Lento" (2a criterion 7, AD-061): speaks `request` stretched to `SlowSpeech.rate`; the same
    /// speaker while speaking stops instead.
    func toggleSlow(_ request: SpeechRequest, for speaker: Speaker) {
        let wasSpeaking = speaking
        stop()
        guard wasSpeaking != speaker else { return }
        speaking = speaker
        let generation = slowGeneration
        slowTask = Task { [weak self] in
            guard let buffer = await SlowSpeech.synthesize(request.text, voiceLanguage: request.voiceLanguage) else {
                self?.slowFinished(generation)
                return
            }
            do {
                let stretched = try SlowSpeech.stretch(buffer)
                guard let self, !Task.isCancelled, generation == self.slowGeneration else { return }
                try self.play(stretched, generation: generation)
            } catch {
                Logger(subsystem: "io.github.gabrielphilipes.verbula", category: "speech")
                    .error("Slow speech failed: \(String(describing: error), privacy: .public)")
                self?.slowFinished(generation)
            }
        }
    }

    func stop() {
        utterance = nil
        speaking = nil
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        slowGeneration += 1
        slowTask?.cancel()
        slowTask = nil
        slowEngine?.stop()
        slowEngine = nil
    }

    private func play(_ buffer: AVAudioPCMBuffer, generation: Int) throws {
        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: buffer.format)
        try engine.start()
        slowEngine = engine
        player.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { [weak self] _ in
            Task { @MainActor in self?.slowFinished(generation) }
        }
        player.play()
    }

    private func slowFinished(_ generation: Int) {
        guard generation == slowGeneration else { return }
        slowEngine?.stop()
        slowEngine = nil
        slowTask = nil
        speaking = nil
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
