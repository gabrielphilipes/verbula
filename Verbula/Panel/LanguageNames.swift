import Capabilities
import Foundation

/// Language names in the app's interface language ("inglês", "Inglês", "INGLÊS").
enum LanguageNames {
    /// The localization the app is running in (only pt-BR in phase 1a).
    static let interfaceLocale = Locale(identifier: Bundle.main.preferredLocalizations.first ?? "pt-BR")

    /// Lowercase, as in "detectado: inglês".
    static func lowercased(_ language: Locale.Language) -> String {
        name(language).lowercased(with: interfaceLocale)
    }

    /// Sentence case, as in "Inglês → Português".
    static func capitalized(_ language: Locale.Language) -> String {
        let name = name(language)
        guard let first = name.first else { return name }
        return String(first).uppercased(with: interfaceLocale) + name.dropFirst()
    }

    /// Column header, as in "INGLÊS".
    static func uppercased(_ language: Locale.Language) -> String {
        name(language).uppercased(with: interfaceLocale)
    }

    /// The catalog name of a stored (canonical) tag: "Inglês", "Português (Brasil)" (AD-054).
    static func name(tag: String) -> String {
        LanguageCatalog.name(of: tag, locale: interfaceLocale)
    }

    /// "Inglês → Português".
    static func direction(_ direction: TranslationDirection) -> String {
        "\(capitalized(direction.source)) → \(capitalized(direction.target))"
    }

    private static func name(_ language: Locale.Language) -> String {
        let code = language.languageCode?.identifier ?? language.minimalIdentifier
        return interfaceLocale.localizedString(forLanguageCode: code) ?? code
    }
}
