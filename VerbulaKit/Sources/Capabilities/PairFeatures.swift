import Foundation
import FoundationModels
import NaturalLanguage

/// State of one feature of a pair (O3, A2; criterion 14).
public enum FeatureState: Sendable, Equatable {
    /// "Disponível".
    case available
    /// "Precisa baixar": translation models or a voice the system has to download.
    case needsDownload
    /// "Indisponível neste Mac" in A2, "Indisponível" in O3: the Mac or the macOS cannot run it
    /// (Apple Intelligence), whatever the languages. O3 shows the Apple Intelligence note (criterion 18).
    case unavailableOnThisMac
    /// "Indisponível": the system has no support for the pair's languages.
    case unavailable
}

/// What works in a pair (F1.2, criterion 14): translation, screen capture (OCR), dictionary form
/// (lemma), explanations with AI and pronunciation. Read with `read(pair:capabilities:sources:)`;
/// the system sources are injected so the rules run in tests.
public struct PairFeatures: Sendable, Equatable {
    public let translation: FeatureState
    public let capture: FeatureState
    /// The pair's languages the OCR reads, study language first (D6: the caption names them).
    public let captureLanguages: [Locale.Language]
    public let dictionaryForm: FeatureState
    public let explanations: FeatureState
    public let pronunciation: FeatureState

    public init(
        translation: FeatureState,
        capture: FeatureState,
        captureLanguages: [Locale.Language],
        dictionaryForm: FeatureState,
        explanations: FeatureState,
        pronunciation: FeatureState
    ) {
        self.translation = translation
        self.capture = capture
        self.captureLanguages = captureLanguages
        self.dictionaryForm = dictionaryForm
        self.explanations = explanations
        self.pronunciation = pronunciation
    }

    /// The system answers `PairFeatures` needs besides `LanguageCapabilities`.
    public struct Sources: Sendable {
        /// The pair's languages the OCR reads (`TextRecognizer.recognitionLanguages(for:)`, the same
        /// rule as ⌃⌥C). Capabilities does not depend on Capture, so the app passes it.
        public var captureLanguages: @Sendable (LanguagePair) -> [Locale.Language]
        /// Whether the `NLTagger` has `.lemma` for a language.
        public var hasLemma: @Sendable (Locale.Language) -> Bool
        /// Whether the on-device language model runs on this Mac (macOS 26+, Apple Intelligence on
        /// and the model ready).
        public var languageModelOnThisMac: @Sendable () -> Bool
        /// Whether the language model supports a language.
        public var languageModelSupports: @Sendable (Locale.Language) -> Bool

        public init(
            captureLanguages: @escaping @Sendable (LanguagePair) -> [Locale.Language],
            hasLemma: @escaping @Sendable (Locale.Language) -> Bool,
            languageModelOnThisMac: @escaping @Sendable () -> Bool,
            languageModelSupports: @escaping @Sendable (Locale.Language) -> Bool
        ) {
            self.captureLanguages = captureLanguages
            self.hasLemma = hasLemma
            self.languageModelOnThisMac = languageModelOnThisMac
            self.languageModelSupports = languageModelSupports
        }

        /// `NLTagger` and `SystemLanguageModel`, with the app's OCR rule.
        public static func system(
            captureLanguages: @escaping @Sendable (LanguagePair) -> [Locale.Language]
        ) -> Sources {
            Sources(
                captureLanguages: captureLanguages,
                hasLemma: { language in
                    NLTagger.availableTagSchemes(for: .word, language: Self.nlLanguage(language)).contains(.lemma)
                },
                languageModelOnThisMac: {
                    guard #available(macOS 26, *) else { return false }
                    if case .available = SystemLanguageModel.default.availability { return true }
                    return false
                },
                languageModelSupports: { language in
                    guard #available(macOS 26, *) else { return false }
                    return SystemLanguageModel.default.supportsLocale(Locale(identifier: language.minimalIdentifier))
                }
            )
        }

        /// `NLLanguage` uses the language code, and the script for Chinese ("zh-Hans").
        static func nlLanguage(_ language: Locale.Language) -> NLLanguage {
            let tag = LanguageTag.canonical(language)
            return NLLanguage(rawValue: tag.hasPrefix("zh") ? tag : (language.languageCode?.identifier ?? tag))
        }
    }

    /// Criterion 14, one state per feature of `pair`.
    public static func read(
        pair: LanguagePair,
        capabilities: LanguageCapabilities,
        sources: Sources
    ) async -> PairFeatures {
        let statuses = [
            await capabilities.translationStatus(for: pair.fromStudy),
            await capabilities.translationStatus(for: pair.fromNative),
        ]
        let captureLanguages = sources.captureLanguages(pair)
        return PairFeatures(
            translation: translationState(statuses),
            capture: captureLanguages.isEmpty ? .unavailable : .available,
            captureLanguages: captureLanguages,
            dictionaryForm: sources.hasLemma(pair.study) ? .available : .unavailable,
            explanations: explanationsState(
                onThisMac: sources.languageModelOnThisMac(),
                supportsNative: sources.languageModelSupports(pair.native),
                supportsStudy: sources.languageModelSupports(pair.study)
            ),
            pronunciation: capabilities.hasVoice(for: pair.study) ? .available : .needsDownload
        )
    }

    /// "Disponível" when both directions are installed; "Precisa baixar" when one is only supported;
    /// "Indisponível" when the system cannot translate one of them.
    static func translationState(_ statuses: [PairStatus]) -> FeatureState {
        if statuses.contains(.unsupported) { return .unavailable }
        if statuses.contains(.supported) { return .needsDownload }
        return .available
    }

    /// "Disponível" only with the model on this Mac and both languages supported; without the model
    /// it is the Mac (criterion 18's note), otherwise the languages.
    static func explanationsState(onThisMac: Bool, supportsNative: Bool, supportsStudy: Bool) -> FeatureState {
        guard onThisMac else { return .unavailableOnThisMac }
        return supportsNative && supportsStudy ? .available : .unavailable
    }
}
