import Capabilities
import Foundation
import FoundationModels

/// The card's on-device model texts (criteria 12, 14, F4.4): the word's sense in its sentence and
/// the explanation. macOS 26+ with Apple Intelligence, checked at runtime (FoundationModels is
/// weak-linked through the deployment target). Every request has its own `LanguageModelSession`
/// (External behavior: two requests in one session fail with `concurrentRequests`).
public enum WordExplainer {
    /// Criteria 12, 14, 15: the model runs on this Mac and supports the native language, the
    /// language the texts are written in. Otherwise the line and the section never appear.
    public static func isAvailable(for pair: LanguagePair) -> Bool {
        guard #available(macOS 26, *) else { return false }
        guard case .available = SystemLanguageModel.default.availability else { return false }
        return SystemLanguageModel.default.supportsLocale(Locale(identifier: LanguageTag.canonical(pair.native)))
    }

    public enum Failure: Error {
        case unavailable
    }

    /// "nesta frase: <sentido>" (criterion 12): snapshots of the sense line as it arrives; the last
    /// one is the whole line. Throws when the generation fails (criterion 15).
    public static func senseInSentence(word: String, sentence: String, pair: LanguagePair) -> AsyncThrowingStream<String, Error> {
        stream { continuation in
            guard #available(macOS 26, *) else { throw Failure.unavailable }
            let names = Names(pair)
            let session = LanguageModelSession(instructions: """
                The study language is \(names.study). The native language is \(names.native). \
                You translate one word or expression of a sentence from the study language into the \
                native language, by its meaning in that sentence. Beware of false cognates.
                """)
            let prompt = """
                Sentence (\(names.study)): \(sentence)
                Word (\(names.study)): \(word)
                Translate the word into \(names.native) by its meaning in this sentence.
                """
            for try await snapshot in session.streamResponse(to: prompt, generating: GeneratedSense.self) {
                if let sense = snapshot.content.sense {
                    continuation.yield(ExplanationText.senseLine(sense, of: word))
                }
            }
        }
    }

    /// "EXPLICAÇÃO" (criterion 14): snapshots of the Markdown explanation (`ExplanationText`) as it
    /// arrives; the last one is the whole text. Throws when the generation fails (criterion 15).
    public static func explanation(word: String, sentence: String, pair: LanguagePair) -> AsyncThrowingStream<String, Error> {
        stream { continuation in
            guard #available(macOS 26, *) else { throw Failure.unavailable }
            let names = Names(pair)
            let session = LanguageModelSession(instructions: """
                The study language is \(names.study). The native language is \(names.native). \
                You explain a word or expression of the study language to a learner whose native language is the \
                native language. Write the explanation in the native language. Write the examples and \
                the word combinations you quote in the study language. Be accurate; warn about a false \
                cognate only when the word looks like a native word with a different meaning.
                """)
            let prompt = """
                Word (\(names.study)): \(word)
                Sentence (\(names.study)): \(sentence)
                Explain the word in \(names.native). The examples must be in \(names.study), the same \
                language as the sentence above.
                """
            for try await snapshot in session.streamResponse(to: prompt, generating: GeneratedExplanation.self) {
                let content = snapshot.content
                continuation.yield(ExplanationText.markdown(
                    falseCognate: content.falseCognate,
                    meaning: content.meaning,
                    usage: content.usage,
                    examples: content.examples ?? []
                ))
            }
        }
    }

    /// A stream fed by `body` in a task that stops when the consumer stops listening.
    private static func stream(
        _ body: @escaping @Sendable (AsyncThrowingStream<String, Error>.Continuation) async throws -> Void
    ) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await body(continuation)
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// English names of the pair's languages, for the prompts ("English", "Portuguese (Brazil)").
    private struct Names {
        let native: String
        let study: String

        init(_ pair: LanguagePair) {
            let english = Locale(identifier: "en")
            func name(_ language: Locale.Language) -> String {
                let tag = LanguageTag.canonical(language)
                return english.localizedString(forIdentifier: tag) ?? tag
            }
            native = name(pair.native)
            study = name(pair.study)
        }
    }
}

@available(macOS 26, *)
@Generable
struct GeneratedSense {
    @Guide(description: "How the word is best translated into the native language in this sentence: one to five words in the native language, lowercase.")
    var sense: String
}

@available(macOS 26, *)
@Generable
struct GeneratedExplanation {
    @Guide(description: "If the word looks like a word of the native language with a different meaning, one sentence in the native language warning about it. Empty otherwise.")
    var falseCognate: String
    @Guide(description: "What the word means, in one or two short sentences in the native language.")
    var meaning: String
    @Guide(description: "One or two short sentences in the native language about the register (formal, neutral, informal or slang), where the word is common and its common combinations, quoting the combinations in the study language.")
    var usage: String
    @Guide(description: "Two or three short example sentences written in the study language, never translated, each containing the word.", .count(2...3))
    var examples: [String]
}
