import Capabilities
import Foundation
import FoundationModels

/// Why a paragraph has no corrections (criteria 16, 16b, 17).
public enum WritingFailure: Error, Equatable {
    /// The paragraph is beyond the model's context window (criterion 17).
    case tooLong
    /// The system limited the request, the app being in the background (criterion 16b).
    case rateLimited
    /// Any other model error, `guardrailViolation` included (criterion 16).
    case failed
}

/// The on-device model texts of the J3 (F7). Every request has its own session (External behavior:
/// two requests in one session fail with `concurrentRequests`). Injected so the rules run in tests.
public protocol WritingModel: Sendable {
    /// The same paragraph with only its mistakes fixed (Q2). Throws `WritingFailure` or `CancellationError`.
    func correct(_ paragraph: String, pair: LanguagePair) async throws -> String
    /// Criterion 13: why `change` is right in `paragraph`, in one or two short sentences in the
    /// native language; study-language words between asterisks (Markdown italics).
    func explain(_ change: TextChange, in paragraph: String, pair: LanguagePair) async throws -> String
    /// Criterion 25 (F7.3): the paragraph rewritten to sound more natural in `tone`, in the study
    /// language, without translating.
    func rewrite(_ paragraph: String, tone: WritingTone, pair: LanguagePair) async throws -> String
}

/// Criterion 1 (F7.5, Q12-1): the J3 exists when the model runs on this Mac and supports both
/// languages of the pair.
public enum WritingAvailability {
    public static func isAvailable(
        _ pair: LanguagePair,
        modelOnThisMac: Bool,
        supports: (Locale.Language) -> Bool
    ) -> Bool {
        modelOnThisMac && supports(pair.native) && supports(pair.study)
    }

    /// `SystemLanguageModel`.
    public static func system(_ pair: LanguagePair) -> Bool {
        guard #available(macOS 26, *) else { return false }
        let model = SystemLanguageModel.default
        let onThisMac: Bool = if case .available = model.availability { true } else { false }
        return isAvailable(pair, modelOnThisMac: onThisMac) { language in
            model.supportsLocale(Locale(identifier: LanguageTag.canonical(language)))
        }
    }
}

/// `LanguageModelSession`, one per request (macOS 26+, checked at runtime).
public struct OnDeviceWritingModel: WritingModel {
    public init() {}

    public func correct(_ paragraph: String, pair: LanguagePair) async throws -> String {
        guard #available(macOS 26, *) else { throw WritingFailure.failed }
        let study = Self.name(pair.study)
        let session = LanguageModelSession(instructions: """
            You proofread text written in \(study) by a learner. You fix only grammar, spelling, \
            word choice and capitalization mistakes, changing as few words as possible. You keep \
            the meaning, the tone and every correct word. You never translate, never rephrase \
            correct sentences and never add or remove sentences. A paragraph without mistakes, or \
            not written in \(study), is returned unchanged.
            """)
        do {
            return try await session.respond(to: paragraph, generating: CorrectedParagraph.self).content.paragraph
        } catch {
            throw Self.failure(error)
        }
    }

    public func explain(_ change: TextChange, in paragraph: String, pair: LanguagePair) async throws -> String {
        guard #available(macOS 26, *) else { throw WritingFailure.failed }
        let study = Self.name(pair.study)
        let native = Self.name(pair.native)
        let session = LanguageModelSession(instructions: """
            You are a \(study) teacher for a learner whose native language is \(native). You explain \
            one correction of a \(study) sentence in \(native), in one or two short sentences, citing \
            only the words that changed. Write \(study) words between asterisks, like *by*. Never \
            translate the sentence.
            """)
        let prompt = """
            Sentence (\(study)): \(paragraph)
            Correction: "\(change.original)" → "\(change.replacement)"
            Explain in \(native) why the correction is right.
            """
        do {
            return try await session.respond(to: prompt, generating: CorrectionExplanation.self).content.explanation
        } catch {
            throw Self.failure(error)
        }
    }

    public func rewrite(_ paragraph: String, tone: WritingTone, pair: LanguagePair) async throws -> String {
        guard #available(macOS 26, *) else { throw WritingFailure.failed }
        let study = Self.name(pair.study)
        let register = tone == .formal ? "formal, polite and professional" : "casual, friendly and relaxed"
        let session = LanguageModelSession(instructions: """
            You rewrite text written in \(study) by a learner so it sounds natural to a native \
            speaker, in a \(register) tone. You keep the meaning, every fact and every name, and you \
            write only in \(study): you never translate. You return one paragraph, without line breaks.
            """)
        do {
            return try await session.respond(to: paragraph, generating: RewrittenParagraph.self).content.paragraph
        } catch {
            throw Self.failure(error)
        }
    }

    @available(macOS 26, *)
    static func failure(_ error: Error) -> Error {
        if error is CancellationError { return error }
        guard let generation = error as? LanguageModelSession.GenerationError else { return WritingFailure.failed }
        switch generation {
        case .exceededContextWindowSize: return WritingFailure.tooLong
        case .rateLimited: return WritingFailure.rateLimited
        default: return WritingFailure.failed
        }
    }

    /// English name of a language for the prompts ("English").
    static func name(_ language: Locale.Language) -> String {
        let tag = LanguageTag.canonical(language)
        return Locale(identifier: "en").localizedString(forIdentifier: tag) ?? tag
    }
}

@available(macOS 26, *)
@Generable
struct CorrectionExplanation {
    @Guide(description: "One or two short sentences in the native language explaining the correction.")
    var explanation: String
}

@available(macOS 26, *)
@Generable
struct RewrittenParagraph {
    @Guide(description: "The paragraph rewritten to sound natural in the requested tone, in the same language.")
    var paragraph: String
}

@available(macOS 26, *)
@Generable
struct CorrectedParagraph {
    @Guide(description: "The same paragraph with only its mistakes fixed.")
    var paragraph: String
}
