import Capabilities
import Capture
import Foundation
import FoundationModels
import NaturalLanguage

/// A2 "Recursos: <nativo> → <estudo>" (1c criterion 37): the state of each feature of a pair, with
/// the four labels of the A2.
enum FeatureState: Equatable {
    /// "Disponível".
    case available
    /// "Precisa baixar".
    case needsDownload
    /// "Indisponível neste Mac": the Mac or the macOS cannot run it (AI without Apple Intelligence
    /// or before macOS 26).
    case unavailableOnThisMac
    /// "Indisponível": the language has no support.
    case unavailable
}

/// The five rows of the A2 features section.
struct PairFeatureStates: Equatable {
    var translation: FeatureState
    var ocr: FeatureState
    var lemma: FeatureState
    var ai: FeatureState
    var voice: FeatureState
}

/// Reads `PairFeatureStates` for a pair with the rules of 1c criterion 14 (the O3 `PairFeatures`).
/// The A2 section depends only on this one function.
enum PairFeatureStatesReader {
    static func read(_ pair: LanguagePair, capabilities: LanguageCapabilities) async -> PairFeatureStates {
        async let there = capabilities.translationStatus(for: pair.fromNative)
        async let back = capabilities.translationStatus(for: pair.fromStudy)
        // Same rule as ⌃⌥C (1b criterion 27); the Vision list may load the framework, so off the main actor.
        let ocr = await Task.detached(priority: .utility) { TextRecognizer().supportsCapture(for: pair) }.value
        let statuses = await [there, back]

        let translation: FeatureState = if statuses.allSatisfy({ $0 == .installed }) {
            .available
        } else if statuses.contains(.unsupported) {
            .unavailable
        } else {
            .needsDownload
        }
        return PairFeatureStates(
            translation: translation,
            ocr: ocr ? .available : .unavailable,
            lemma: hasLemma(pair.study) ? .available : .unavailable,
            ai: aiState(pair),
            voice: capabilities.hasVoice(for: pair.study) ? .available : .needsDownload
        )
    }

    /// The `NLTagger` has `.lemma` for the study language (English yes, German no).
    private static func hasLemma(_ language: Locale.Language) -> Bool {
        let tag = LanguageTag.canonical(language)
        // `NLLanguage` uses "pt" for both Portuguese variants and keeps the Chinese scripts.
        let code = tag.hasPrefix("pt") ? "pt" : tag
        return NLTagger.availableTagSchemes(for: .word, language: NLLanguage(rawValue: code)).contains(.lemma)
    }

    /// macOS 26+ with the system model available and both languages supported; otherwise
    /// "Indisponível neste Mac" when the Mac or macOS is the cause, "Indisponível" for the language.
    private static func aiState(_ pair: LanguagePair) -> FeatureState {
        guard #available(macOS 26, *) else { return .unavailableOnThisMac }
        let model = SystemLanguageModel.default
        guard case .available = model.availability else { return .unavailableOnThisMac }
        let supported = [pair.native, pair.study].allSatisfy {
            model.supportsLocale(Locale(identifier: $0.minimalIdentifier))
        }
        return supported ? .available : .unavailable
    }
}
