import Foundation

/// The native language and the study language the app works with. Since phase 1c it comes from the
/// active `StudyLanguage` (AD-056) and changes while the app runs.
public struct LanguagePair: Sendable, Hashable {
    public let native: Locale.Language
    public let study: Locale.Language

    public init(native: Locale.Language, study: Locale.Language) {
        self.native = native
        self.study = study
    }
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
