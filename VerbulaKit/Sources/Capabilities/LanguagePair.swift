import Foundation

/// The native language and the study language the app works with (AD-010: fixed in phase 1a).
public struct LanguagePair: Sendable, Hashable {
    public let native: Locale.Language
    public let study: Locale.Language

    public init(native: Locale.Language, study: Locale.Language) {
        self.native = native
        self.study = study
    }

    /// Phase 1a pair (AD-010): native Portuguese (pt-BR), study English, whatever the system language.
    /// The author's Mac runs in English on purpose; choosing the pair arrives with onboarding in 1b.
    public static let phase1a = LanguagePair(
        native: Locale.Language(identifier: "pt-BR"),
        study: Locale.Language(identifier: "en")
    )
}

/// One direction of translation inside a pair.
public struct TranslationDirection: Sendable, Hashable {
    public let source: Locale.Language
    public let target: Locale.Language

    public init(source: Locale.Language, target: Locale.Language) {
        self.source = source
        self.target = target
    }
}

extension LanguagePair {
    /// study → native ("Inglês → Português" for a Portuguese speaker studying English).
    public var fromStudy: TranslationDirection { .init(source: study, target: native) }
    /// native → study.
    public var fromNative: TranslationDirection { .init(source: native, target: study) }
}
