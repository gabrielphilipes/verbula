import Capabilities
import Foundation

/// A text to speak and the voice language to speak it with (criteria 15, 16).
public struct SpeechRequest: Equatable, Sendable {
    public let text: String
    /// BCP-47 for `AVSpeechSynthesisVoice(language:)`, as `LanguageCapabilities.voiceLanguage` picks it.
    public let voiceLanguage: String
}

extension TranslationController {
    /// "Ouvir" exists only when some voice speaks the study language (criterion 16).
    public var showsListenButton: Bool {
        capabilities.hasVoice(for: pair.study)
    }

    /// What "Ouvir" speaks: the text that is in the study language, the source or the translation
    /// depending on the direction (criterion 15). `nil` disables the button.
    public var studySpeech: SpeechRequest? {
        guard let voice = capabilities.voiceLanguage(for: pair.study) else { return nil }
        if direction.source == pair.study {
            guard Self.isSpeakable(sourceText) else { return nil }
            return SpeechRequest(text: sourceText, voiceLanguage: voice)
        }
        guard let translation = copyableTranslation else { return nil }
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
