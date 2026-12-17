import Foundation
import Translation

public enum TranslationProbe {
    public enum Outcome: Sendable {
        case translated(text: String, ms: Int)
        case needsDownload
        case unsupported
        case failed(String)
    }

    public static func status(_ d: Direction) async -> LanguageAvailability.Status {
        await LanguageAvailability().status(from: d.source.language, to: d.target.language)
    }

    public static func describe(_ s: LanguageAvailability.Status) -> String {
        switch s {
        case .installed: "installed"
        case .supported: "supported (needs download)"
        case .unsupported: "unsupported"
        @unknown default: "unknown"
        }
    }

    /// The view-less path: `TranslationSession(installedSource:target:)`, macOS 26+.
    public static func translateWithoutView(_ text: String, _ d: Direction) async -> Outcome {
        guard #available(macOS 26.0, *) else { return .failed("init(installedSource:) needs macOS 26") }
        switch await status(d) {
        case .supported: return .needsDownload
        case .unsupported: return .unsupported
        default: break
        }
        do {
            let session = TranslationSession(installedSource: d.source.language, target: d.target.language)
            let start = ContinuousClock.now
            let response = try await session.translate(text)
            return .translated(text: response.targetText, ms: milliseconds(since: start))
        } catch {
            return .failed(String(describing: error))
        }
    }

    /// Warm measurements on one view-less session: the same paragraph three times, then the paragraph
    /// split into sentences and sent as one batch. Separates session start-up from translation cost.
    public static func warmTimings(_ text: String, _ d: Direction) async -> [String] {
        guard #available(macOS 26.0, *) else { return ["requires macOS 26"] }
        guard await status(d) == .installed else { return ["not installed"] }
        let session = TranslationSession(installedSource: d.source.language, target: d.target.language)
        var lines: [String] = []
        do {
            for i in 1...3 {
                let start = ContinuousClock.now
                _ = try await session.translate(text)
                lines.append("parágrafo #\(i) na mesma sessão: \(milliseconds(since: start)) ms")
            }
            var sentences: [String] = []
            text.enumerateSubstrings(in: text.startIndex..<text.endIndex, options: .bySentences) { s, _, _, _ in
                if let s { sentences.append(s) }
            }
            let start = ContinuousClock.now
            let out = try await session.translations(from: sentences.map { .init(sourceText: $0) })
            lines.append("lote de \(sentences.count) frases: \(milliseconds(since: start)) ms (\(out.count) respostas)")
        } catch {
            lines.append("erro - \(error)")
        }
        return lines
    }

    /// Translates with a session obtained however the caller got it (e.g. `.translationTask()`).
    public static func translate(_ text: String, with session: sending TranslationSession) async -> Outcome {
        do {
            let start = ContinuousClock.now
            let response = try await session.translate(text)
            return .translated(text: response.targetText, ms: milliseconds(since: start))
        } catch {
            return .failed(String(describing: error))
        }
    }

    public static func describe(_ o: Outcome) -> String {
        switch o {
        case .translated(let text, let ms): "ok \(ms) ms - \(text)"
        case .needsDownload: "precisa baixar"
        case .unsupported: "par não suportado"
        case .failed(let e): "erro - \(e)"
        }
    }
}
