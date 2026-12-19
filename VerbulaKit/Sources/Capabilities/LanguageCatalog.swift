import Foundation
import Translation

/// The languages the O2 and A2 pickers offer (criterion 6, Q13, AD-054): one entry per canonical tag
/// (`LanguageTag`) of the system's translation languages, sorted by name in the interface language.
/// Only Português (Brasil)/(Portugal) and Chinês (simplificado)/(tradicional) stay apart.
public struct LanguageCatalog: Sendable {
    public struct Entry: Sendable, Hashable, Identifiable {
        /// Canonical tag, the value stored (`en`, `pt-BR`, `zh-Hant`).
        public let tag: String
        /// Name in the interface language, sentence case ("Inglês", "Português (Brasil)").
        public let name: String
        /// The variant of the system list handed to the system APIs (`pt` for `pt-BR`).
        public let systemLanguage: Locale.Language

        public var id: String { tag }

        public init(tag: String, name: String, systemLanguage: Locale.Language) {
            self.tag = tag
            self.name = name
            self.systemLanguage = systemLanguage
        }
    }

    /// Sorted by `name`.
    public let entries: [Entry]

    /// - Parameters:
    ///   - supported: the system's translation languages (`LanguageAvailability().supportedLanguages`).
    ///   - locale: the interface language, for the names and their order.
    public init(supported: [Locale.Language], locale: Locale) {
        let groups = Dictionary(grouping: supported, by: LanguageTag.canonical)
        entries = groups.map { tag, variants in
            Entry(tag: tag, name: Self.name(of: tag, locale: locale), systemLanguage: Self.systemVariant(of: tag, among: variants))
        }
        .sorted { lhs, rhs in
            let order = lhs.name.compare(rhs.name, options: [.caseInsensitive, .diacriticInsensitive], locale: locale)
            return order == .orderedSame ? lhs.tag < rhs.tag : order == .orderedAscending
        }
    }

    /// Reads the system list. Must not be awaited with the main thread blocked (External behavior).
    public static func system(locale: Locale) async -> LanguageCatalog {
        LanguageCatalog(supported: await LanguageAvailability().supportedLanguages, locale: locale)
    }

    public func entry(for tag: String) -> Entry? {
        entries.first { $0.tag == tag }
    }

    /// The variant of the current list with this tag, for the system APIs; `nil` when the system
    /// does not translate the language any more.
    public func systemLanguage(for tag: String) -> Locale.Language? {
        entry(for: tag)?.systemLanguage
    }

    /// The entry of the system language (criterion 8): `en-BR` → Inglês, `pt-PT` → Português
    /// (Portugal); `nil` when the language is not in the catalog (`ca`).
    public func entry(matching systemLanguage: Locale.Language) -> Entry? {
        entry(for: LanguageTag.canonical(systemLanguage))
    }

    /// Criterion 7 (F1.1): the entries other than `native` whose pair with it is not `unsupported`
    /// in either direction, in catalog order.
    public func studyOptions(native: Entry, capabilities: LanguageCapabilities) async -> [Entry] {
        let candidates = entries.filter { $0.tag != native.tag }
        let supported = await withTaskGroup(of: (String, Bool).self) { group in
            for candidate in candidates {
                group.addTask {
                    let pair = LanguagePair(native: native.systemLanguage, study: candidate.systemLanguage)
                    async let there = capabilities.translationStatus(for: pair.fromNative)
                    async let back = capabilities.translationStatus(for: pair.fromStudy)
                    let statuses = await [there, back]
                    return (candidate.tag, !statuses.contains(.unsupported))
                }
            }
            var result: Set<String> = []
            for await (tag, ok) in group where ok { result.insert(tag) }
            return result
        }
        return candidates.filter { supported.contains($0.tag) }
    }

    /// Criteria 7, 38: whether the pair of two catalog tags is not `unsupported` in either
    /// direction; `false` for a tag the catalog does not have.
    public func pairSupported(native: String, study: String, capabilities: LanguageCapabilities) async -> Bool {
        guard let native = systemLanguage(for: native), let study = systemLanguage(for: study) else { return false }
        let pair = LanguagePair(native: native, study: study)
        async let there = capabilities.translationStatus(for: pair.fromNative)
        async let back = capabilities.translationStatus(for: pair.fromStudy)
        return await ![there, back].contains(.unsupported)
    }

    // MARK: Rules

    /// Without region first; then the language's default region; then the first by identifier
    /// (`en, en-GB` → `en`; `zh-HK, zh-TW` → `zh-TW`; `ar-AE, ar-SA` → `ar-AE`).
    static func systemVariant(of tag: String, among variants: [Locale.Language]) -> Locale.Language {
        let sorted = variants.sorted { $0.minimalIdentifier < $1.minimalIdentifier }
        if let plain = sorted.first(where: { Locale.Language(identifier: $0.minimalIdentifier).region == nil }) {
            return plain
        }
        let defaultRegion = Locale.Language(identifier: Locale.Language(identifier: tag).maximalIdentifier).region
        if let defaultRegion,
           let regional = sorted.first(where: { Locale.Language(identifier: $0.maximalIdentifier).region == defaultRegion }) {
            return regional
        }
        return sorted[0]
    }

    /// "Inglês", "Português (Brasil)", "Chinês (simplificado)".
    public static func name(of tag: String, locale: Locale) -> String {
        let language = Locale.Language(identifier: tag)
        let code = language.languageCode?.identifier ?? tag
        let base = locale.localizedString(forLanguageCode: code) ?? tag
        var name = base
        if tag.contains("-") {
            let full = locale.localizedString(forIdentifier: tag) ?? base
            if full.contains("(") {
                // "português (Brasil)"
                name = full
            } else {
                // "chinês simplificado" / "Chinese, Simplified": the qualifier goes in parentheses.
                var qualifier = full
                if qualifier.lowercased(with: locale).hasPrefix(base.lowercased(with: locale)) {
                    qualifier = String(qualifier.dropFirst(base.count))
                }
                qualifier = qualifier.trimmingCharacters(in: CharacterSet(charactersIn: " ,").union(.whitespaces))
                if qualifier.isEmpty, let script = language.script?.identifier {
                    qualifier = locale.localizedString(forScriptCode: script) ?? script
                }
                name = qualifier.isEmpty ? base : "\(base) (\(qualifier))"
            }
        }
        guard let first = name.first else { return name }
        return String(first).uppercased(with: locale) + name.dropFirst()
    }
}
