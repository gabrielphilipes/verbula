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
    /// Only examples that `ExampleCheck` accepts (study language, containing the word) are shown:
    /// while streaming, the finished ones; at the end, all of them. When none is accepted, the
    /// examples are asked once more; if none passes again, the explanation ends without examples.
    public static func explanation(of target: WordTarget, sentence: String, pair: LanguagePair) -> AsyncThrowingStream<String, Error> {
        stream { continuation in
            guard #available(macOS 26, *) else { throw Failure.unavailable }
            let names = Names(pair)
            let word = target.title
            let session = LanguageModelSession(instructions: """
                The study language is \(names.study). The native language is \(names.native). \
                You explain a word or expression of the study language to a learner whose native language is the \
                native language. Write the explanation in the native language, without examples in it. \
                Write the examples in \(names.study) only, never in \(names.native): each example is a \
                full \(names.study) sentence that contains "\(word)" or one of its forms. Quote word \
                combinations in \(names.study). Be accurate; warn about a false cognate only when the \
                word looks like a native word with a different meaning.
                """)
            let prompt = """
                Word (\(names.study)): \(word)
                Sentence (\(names.study)): \(sentence)
                Explain the word in \(names.native). Then write two or three new example sentences in \
                \(names.study), each containing "\(word)", like the sentence above.
                """
            var last: GeneratedExplanation.PartiallyGenerated?
            for try await snapshot in session.streamResponse(to: prompt, generating: GeneratedExplanation.self) {
                let content = snapshot.content
                last = content
                // The last example may still be arriving: only finished ones are checked and shown.
                let finished = (content.examples ?? []).dropLast()
                continuation.yield(ExplanationText.markdown(
                    falseCognate: content.falseCognate,
                    meaning: content.meaning,
                    usage: content.usage,
                    examples: ExampleCheck.accepted(Array(finished), for: target, pair: pair)
                ))
            }
            guard let last else { return }
            var examples = ExampleCheck.accepted(last.examples ?? [], for: target, pair: pair)
            if examples.isEmpty {
                examples = (try? await retryExamples(word: word, sentence: sentence, names: names))
                    .map { ExampleCheck.accepted($0, for: target, pair: pair) } ?? []
            }
            continuation.yield(ExplanationText.markdown(
                falseCognate: last.falseCognate,
                meaning: last.meaning,
                usage: last.usage,
                examples: examples
            ))
        }
    }

    /// The one retry of the examples, in a session of its own (External behavior).
    @available(macOS 26, *)
    private static func retryExamples(word: String, sentence: String, names: Names) async throws -> [String] {
        let session = LanguageModelSession(instructions: """
            You write short example sentences in \(names.study) for a learner. Every sentence is \
            written in \(names.study) only, never in \(names.native), and contains "\(word)".
            """)
        let prompt = """
            Write two or three new \(names.study) sentences that contain "\(word)", used as in: \(sentence)
            """
        return try await session.respond(to: prompt, generating: GeneratedExamples.self).content.examples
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
    @Guide(description: "What the word means, in one or two short sentences in the native language, without examples.")
    var meaning: String
    @Guide(description: "One or two short sentences in the native language about the register (formal, neutral, informal or slang), where the word is common and its common combinations, quoting the combinations in the study language.")
    var usage: String
    @Guide(description: "Two or three short example sentences written in the study language (the language of the sentence given), never in the native language, each containing the word.", .count(2...3))
    var examples: [String]
}

@available(macOS 26, *)
@Generable
struct GeneratedExamples {
    @Guide(description: "Two or three short example sentences written in the study language, never in the native language, each containing the word.", .count(2...3))
    var examples: [String]
}
