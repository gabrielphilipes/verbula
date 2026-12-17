import AVFoundation
import Foundation
import Synchronization
import Translation

/// Translation status of one direction of a pair, as `LanguageAvailability` reports it.
public enum PairStatus: Sendable, Equatable {
    /// Models on this Mac: translate.
    case installed
    /// The system can translate the pair, but the models were not downloaded (P1 "Baixar", criterion 17).
    case supported
    /// The system cannot translate the pair: the translation section disappears (graceful degradation).
    case unsupported
}

/// The single source the UI uses to show or hide features per language (PRD, Capabilities).
/// The system sources are injected, so the decisions run in tests without the system.
public final class LanguageCapabilities: Sendable {
    public typealias StatusSource = @Sendable (TranslationDirection) async -> PairStatus
    public typealias VoiceSource = @Sendable () -> [String]

    private let statusSource: StatusSource
    private let voiceSource: VoiceSource
    /// Directions already seen as installed; models do not disappear while the app runs.
    private let installed = Mutex<Set<String>>([])
    /// BCP-47 languages of the installed voices, read once.
    private let voices = Mutex<[String]?>(nil)

    /// - Parameters:
    ///   - translationStatus: status of a direction (system: `LanguageAvailability`).
    ///   - voiceLanguages: BCP-47 language of every installed voice (system: `AVSpeechSynthesisVoice`).
    public init(translationStatus: @escaping StatusSource, voiceLanguages: @escaping VoiceSource) {
        self.statusSource = translationStatus
        self.voiceSource = voiceLanguages
    }

    /// Backed by `LanguageAvailability` and `AVSpeechSynthesisVoice`.
    public static let system = LanguageCapabilities(
        translationStatus: { direction in
            switch await LanguageAvailability().status(from: direction.source, to: direction.target) {
            case .installed: .installed
            case .supported: .supported
            case .unsupported: .unsupported
            @unknown default: .unsupported
            }
        },
        voiceLanguages: { AVSpeechSynthesisVoice.speechVoices().map(\.language) }
    )

    // MARK: - Translation

    /// Installed, supported (models to download) or unsupported. `installed` is remembered.
    public func translationStatus(for direction: TranslationDirection) async -> PairStatus {
        let key = Self.key(direction)
        if installed.withLock({ $0.contains(key) }) { return .installed }
        let status = await statusSource(direction)
        if status == .installed {
            installed.withLock { _ = $0.insert(key) }
        }
        return status
    }

    // MARK: - Voices

    /// True when some installed voice speaks `language` (any region of the same language).
    public func hasVoice(for language: Locale.Language) -> Bool {
        voiceLanguage(for: language) != nil
    }

    /// The voice language to ask `AVSpeechSynthesisVoice(language:)` for: the exact language when a
    /// voice has it ("pt-BR"), otherwise the first voice of the same language ("en" → "en-US").
    /// `nil` when no voice speaks the language (criterion 16).
    public func voiceLanguage(for language: Locale.Language) -> String? {
        let available = voices.withLock { cached in
            if let cached { return cached }
            let read = voiceSource()
            cached = read
            return read
        }
        let wanted = language.maximalIdentifier
        if let exact = available.first(where: { Locale.Language(identifier: $0).maximalIdentifier == wanted }) {
            return exact
        }
        guard let code = language.languageCode else { return nil }
        let sameLanguage = available.filter { Locale.Language(identifier: $0).languageCode == code }
        // Prefer the default region of the language ("en" → "en-US" before "en-AU").
        let defaultRegion = Locale.Language(identifier: code.identifier).maximalIdentifier
        return sameLanguage.first { Locale.Language(identifier: $0).maximalIdentifier == defaultRegion }
            ?? sameLanguage.sorted().first
    }

    private static func key(_ direction: TranslationDirection) -> String {
        "\(direction.source.maximalIdentifier)>\(direction.target.maximalIdentifier)"
    }
}
