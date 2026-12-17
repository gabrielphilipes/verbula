import AVFoundation
import CoreServices
import Foundation
import NaturalLanguage

public enum LexiconProbe {
    public struct WordCase: Sendable {
        public let lang: Lang
        public let sentence: String
        public let word: String
        public let expectedLemma: String?
    }

    /// Criterion 7: fixed list per language with irregular verbs and a phrasal verb, tagged in context.
    public static let words: [WordCase] = [
        .init(lang: .en, sentence: "She ran to the station this morning.", word: "ran", expectedLemma: "run"),
        .init(lang: .en, sentence: "We went home after the meeting.", word: "went", expectedLemma: "go"),
        .init(lang: .en, sentence: "He is running the deployment now.", word: "running", expectedLemma: "run"),
        .init(lang: .en, sentence: "The children were playing outside.", word: "children", expectedLemma: "child"),
        .init(lang: .en, sentence: "Her English is better than mine.", word: "better", expectedLemma: "good"),
        .init(lang: .en, sentence: "I had to give up the project.", word: "give", expectedLemma: "give"),
        .init(lang: .en, sentence: "I had to give up the project.", word: "up", expectedLemma: "up"),
        .init(lang: .ptBR, sentence: "Ontem eu fui ao mercado.", word: "fui", expectedLemma: "ir"),
        .init(lang: .ptBR, sentence: "Eu fiz o relatório sozinho.", word: "fiz", expectedLemma: "fazer"),
        .init(lang: .ptBR, sentence: "Ela está correndo no parque.", word: "correndo", expectedLemma: "correr"),
        .init(lang: .ptBR, sentence: "As casas antigas foram reformadas.", word: "casas", expectedLemma: "casa"),
        .init(lang: .ptBR, sentence: "Ele resolveu desistir do curso.", word: "desistir", expectedLemma: "desistir"),
        .init(lang: .ja, sentence: "昨日、駅まで走りました。", word: "走り", expectedLemma: "走る"),
        .init(lang: .ja, sentence: "私たちは会議の後で家に帰った。", word: "帰っ", expectedLemma: "帰る"),
        .init(lang: .ja, sentence: "彼は今朝パンを食べました。", word: "食べ", expectedLemma: "食べる"),
        .init(lang: .ja, sentence: "このプロジェクトをあきらめるしかなかった。", word: "あきらめる", expectedLemma: "あきらめる"),
    ]

    public struct Tag: Sendable {
        public let token: String
        public let lemma: String?
        public let lexicalClass: String?
    }

    static func nl(_ lang: Lang) -> NLLanguage { lang == .ptBR ? .portuguese : NLLanguage(lang.rawValue) }

    public static func schemes(_ lang: Lang) -> [String] {
        NLTagger.availableTagSchemes(for: .word, language: nl(lang)).map(\.rawValue).sorted()
    }

    /// Tags every token of the sentence; the caller finds the target word.
    public static func tag(_ sentence: String, _ lang: Lang) -> [Tag] {
        let tagger = NLTagger(tagSchemes: [.lemma, .lexicalClass])
        tagger.string = sentence
        tagger.setLanguage(nl(lang), range: sentence.startIndex..<sentence.endIndex)
        var out: [Tag] = []
        tagger.enumerateTags(in: sentence.startIndex..<sentence.endIndex, unit: .word, scheme: .lexicalClass,
                             options: [.omitWhitespace, .omitPunctuation]) { cls, range in
            let lemma = tagger.tag(at: range.lowerBound, unit: .word, scheme: .lemma).0?.rawValue
            out.append(Tag(token: String(sentence[range]), lemma: lemma, lexicalClass: cls?.rawValue))
            return true
        }
        return out
    }

    /// Criterion 8: `DCSCopyTextDefinition` with the default dictionaries.
    public static let definitionWords: [Lang: [String]] = [
        .en: ["run", "meeting", "however", "deploy", "give up"],
        .ptBR: ["correr", "reunião", "entretanto", "saudade", "desistir"],
        .ja: ["会議", "走る", "諦める", "勉強", "単語"],
    ]

    public static func definition(_ word: String) -> String? {
        let range = CFRange(location: 0, length: (word as NSString).length)
        guard let def = DCSCopyTextDefinition(nil, word as CFString, range)?.takeRetainedValue() else { return nil }
        return def as String
    }

    // MARK: speech - criterion 9

    public struct Voice: Sendable {
        public let identifier: String
        public let name: String
        public let quality: String
    }

    public static func voices(_ lang: Lang) -> [Voice] {
        let prefix = lang == .ptBR ? "pt-BR" : lang.rawValue
        return AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix(prefix) }
            .map { v in
                let q: String = switch v.quality {
                case .premium: "premium"
                case .enhanced: "enhanced"
                default: "default"
                }
                return Voice(identifier: v.identifier, name: v.name, quality: q)
            }
    }

    /// Synthesizes to buffers (no sound played) and returns the audio duration in seconds.
    @MainActor
    public static func synthesizedDuration(_ text: String, lang: Lang, rate: Float) async -> Double {
        let synth = AVSpeechSynthesizer()
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: lang == .ptBR ? "pt-BR" : lang.rawValue)
        utterance.rate = rate
        return await withCheckedContinuation { cont in
            var frames: AVAudioFrameCount = 0
            var sampleRate: Double = 0
            var done = false
            synth.write(utterance) { buffer in
                guard let pcm = buffer as? AVAudioPCMBuffer else { return }
                if pcm.frameLength == 0 {
                    if !done { done = true; cont.resume(returning: sampleRate > 0 ? Double(frames) / sampleRate : 0) }
                    return
                }
                frames += pcm.frameLength
                sampleRate = pcm.format.sampleRate
            }
        }
    }
}
