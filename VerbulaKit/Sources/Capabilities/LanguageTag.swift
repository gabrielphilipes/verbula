import Foundation

/// Door 2 of phase 1c (AD-054): the tag stored for a language in `StudyLanguage` and in new history
/// records. A fixed rule that never reads the system's language list, so an update of macOS that
/// changes the list's format cannot change a stored tag, split the history or duplicate a pair.
public enum LanguageTag {
    /// The language code, except that Portuguese keeps its two written standards and Chinese its
    /// two scripts:
    /// - `en`, `en-US`, `en_GB` → `en`; `ar-AE`, `ar-SA`, `ar` → `ar`;
    /// - `pt`, `pt-BR`, `pt_BR` → `pt-BR`; `pt-PT` → `pt-PT`;
    /// - `zh`, `zh_CN`, `zh-Hans` → `zh-Hans`; `zh-TW`, `zh-HK`, `zh-MO`, `zh-Hant` → `zh-Hant`.
    public static func canonical(_ language: Locale.Language) -> String {
        // `Locale.Language(identifier:)` keeps only what the identifier says; the system list gives
        // maximized values (`pt` comes with region BR), which give the same answer.
        let code = language.languageCode?.identifier ?? language.minimalIdentifier
        switch code {
        case "pt":
            return language.region?.identifier == "PT" ? "pt-PT" : "pt-BR"
        case "zh":
            if let script = language.script?.identifier {
                return script == "Hant" ? "zh-Hant" : "zh-Hans"
            }
            let traditionalRegions: Set<String> = ["TW", "HK", "MO"]
            return traditionalRegions.contains(language.region?.identifier ?? "") ? "zh-Hant" : "zh-Hans"
        default:
            return code
        }
    }

    /// Canonical tag of a stored or typed identifier ("en_GB" → "en").
    public static func canonical(_ identifier: String) -> String {
        canonical(Locale.Language(identifier: identifier))
    }
}
