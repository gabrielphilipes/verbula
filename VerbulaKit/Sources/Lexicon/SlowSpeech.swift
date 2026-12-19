@preconcurrency import AVFoundation
import Foundation

/// "Lento" (criterion 7, AD-061): the speech of a word, synthesized without playing and stretched to
/// 0.6× with `AVAudioUnitTimePitch`, same pitch. The synthesizer's own rate barely lengthens it.
public enum SlowSpeech {
    /// Q10: "a ~0,6× da velocidade".
    public static let rate: Float = 0.6

    /// Synthesizes `text` with the voice of `voiceLanguage` into one PCM buffer
    /// (`AVSpeechSynthesizer.write`, nothing is played). `nil` when the voice gives no audio.
    @MainActor
    public static func synthesize(_ text: String, voiceLanguage: String) async -> AVAudioPCMBuffer? {
        guard let voice = AVSpeechSynthesisVoice(language: voiceLanguage) else { return nil }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        let synthesizer = AVSpeechSynthesizer()
        let collected = Collected()
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            synthesizer.write(utterance) { buffer in
                // The last callback is an empty buffer.
                guard let pcm = buffer as? AVAudioPCMBuffer, pcm.frameLength > 0 else {
                    if collected.finish() { continuation.resume() }
                    return
                }
                collected.append(pcm)
            }
        }
        // Keeps the synthesizer alive until the last buffer.
        withExtendedLifetime(synthesizer) {}
        return joined(collected.buffers)
    }

    /// `buffer` played at `rate` (longer for a rate below 1), rendered offline through
    /// `AVAudioUnitTimePitch`, which changes the speed without changing the pitch.
    public static func stretch(_ buffer: AVAudioPCMBuffer, rate: Float = rate) throws -> AVAudioPCMBuffer {
        let format = buffer.format
        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        let timePitch = AVAudioUnitTimePitch()
        timePitch.rate = rate
        engine.attach(player)
        engine.attach(timePitch)
        engine.connect(player, to: timePitch, format: format)
        engine.connect(timePitch, to: engine.mainMixerNode, format: format)
        let chunk: AVAudioFrameCount = 4096
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: chunk)
        try engine.start()
        defer {
            player.stop()
            engine.stop()
        }
        player.scheduleBuffer(buffer)
        player.play()

        let total = AVAudioFrameCount((Double(buffer.frameLength) / Double(rate)).rounded(.up))
        guard let output = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: total),
              let slice = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: chunk)
        else { throw StretchError.buffer }
        while output.frameLength < total {
            let frames = min(chunk, total - output.frameLength)
            switch try engine.renderOffline(frames, to: slice) {
            case .success:
                append(slice, to: output)
            case .insufficientDataFromInputNode, .cannotDoInCurrentContext:
                continue
            case .error:
                throw StretchError.render
            @unknown default:
                throw StretchError.render
            }
        }
        return output
    }

    public enum StretchError: Error {
        case buffer
        case render
    }

    /// Seconds of audio in `buffer`.
    public static func duration(of buffer: AVAudioPCMBuffer) -> Double {
        Double(buffer.frameLength) / buffer.format.sampleRate
    }

    // MARK: Buffers

    /// The buffers one after the other, in the format of the first.
    static func joined(_ buffers: [AVAudioPCMBuffer]) -> AVAudioPCMBuffer? {
        guard let first = buffers.first else { return nil }
        let frames = buffers.reduce(AVAudioFrameCount(0)) { $0 + $1.frameLength }
        guard let output = AVAudioPCMBuffer(pcmFormat: first.format, frameCapacity: frames) else { return nil }
        for buffer in buffers where buffer.format == first.format {
            append(buffer, to: output)
        }
        return output
    }

    private static func append(_ buffer: AVAudioPCMBuffer, to output: AVAudioPCMBuffer) {
        let frames = min(buffer.frameLength, output.frameCapacity - output.frameLength)
        let channels = Int(buffer.format.channelCount)
        let start = Int(output.frameLength)
        let bytesPerFrame = Int(buffer.format.streamDescription.pointee.mBytesPerFrame)
        let source = UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList)
        let destination = UnsafeMutableAudioBufferListPointer(output.mutableAudioBufferList)
        for channel in 0..<min(channels, source.count, destination.count) {
            guard let from = source[channel].mData, let to = destination[channel].mData else { continue }
            (to + start * bytesPerFrame).copyMemory(from: from, byteCount: Int(frames) * bytesPerFrame)
        }
        output.frameLength += frames
    }

    /// Buffers handed over by the synthesizer's callback, which runs off the main actor. Read only
    /// after the last callback, so a lock around the writes is enough.
    private final class Collected: @unchecked Sendable {
        private let lock = NSLock()
        private var storage: [AVAudioPCMBuffer] = []
        private var finished = false

        var buffers: [AVAudioPCMBuffer] { lock.withLock { storage } }

        func append(_ buffer: AVAudioPCMBuffer) {
            lock.withLock { storage.append(buffer) }
        }

        /// True the first time only, so the continuation resumes once.
        func finish() -> Bool {
            lock.withLock {
                defer { finished = true }
                return !finished
            }
        }
    }
}
