import Capabilities
import Foundation

/// A text to speak and the voice language to speak it with (criteria 15, 16).
public struct SpeechRequest: Equatable, Sendable {
    public let text: String
    /// BCP-47 for `AVSpeechSynthesisVoice(language:)`, as `LanguageCapabilities.voiceLanguage` picks it.
    public let voiceLanguage: String

    public init(text: String, voiceLanguage: String) {
        self.text = text
        self.voiceLanguage = voiceLanguage
    }
}

extension TranslationController {
    /// "Ouvir tradução" exists only when some voice speaks the target language of the current
    /// direction (criterion 16).
    public var showsListenButton: Bool {
        capabilities.hasVoice(for: direction.target)
    }

    /// What "Ouvir tradução" speaks: the translation of the current text, in the target language of
    /// the direction (Portuguese for Inglês → Português, English for Português → Inglês). `nil`
    /// disables the button: empty field, translation pending, failed or models missing.
    public var translationSpeech: SpeechRequest? {
        guard let translation = copyableTranslation,
              let voice = capabilities.voiceLanguage(for: direction.target) else { return nil }
        return SpeechRequest(text: translation, voiceLanguage: voice)
    }

    /// What the speaker icon of the source column speaks: the source text. `nil` hides the icon
    /// (empty field, as in `p1-vazio`, or no voice for the source language, criterion 16).
    public var sourceSpeech: SpeechRequest? {
        guard Self.isSpeakable(sourceText),
              let voice = capabilities.voiceLanguage(for: direction.source) else { return nil }
        return SpeechRequest(text: sourceText, voiceLanguage: voice)
    }

    private static func isSpeakable(_ text: String) -> Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
