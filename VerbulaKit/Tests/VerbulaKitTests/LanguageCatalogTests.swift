import Capabilities
import Foundation
import Synchronization
import Testing

@Suite("LanguageTag.canonical (door 2, AD-054)")
struct LanguageTagTests {
    @Test(arguments: [
        ("en", "en"), ("en-US", "en"), ("en_GB", "en"),
        ("pt", "pt-BR"), ("pt-BR", "pt-BR"), ("pt_BR", "pt-BR"), ("pt-PT", "pt-PT"),
        ("zh", "zh-Hans"), ("zh_CN", "zh-Hans"), ("zh-Hans", "zh-Hans"),
        ("zh-TW", "zh-Hant"), ("zh-HK", "zh-Hant"), ("zh-Hant", "zh-Hant"), ("zh_TW", "zh-Hant"),
        ("ar-AE", "ar"), ("ar-SA", "ar"), ("ar", "ar"),
    ])
    func canonicalTag(identifier: String, tag: String) {
        #expect(LanguageTag.canonical(Locale.Language(identifier: identifier)) == tag)
        #expect(LanguageTag.canonical(identifier) == tag)
    }
}

@Suite("LanguageCatalog (criteria 6-8)")
struct LanguageCatalogTests {
    static let portuguese = Locale(identifier: "pt-BR")

    /// `LanguageAvailability().supportedLanguages` on macOS 27.2.1, 2026-12-18 (External behavior).
    static let system47 = "ar-AE,ar-SA,da,de,de-AT,de-CH,en,en-AU,en-CA,en-GB,en-IE,en-IN,en-NZ,en-SG,en-ZA,es,es-CL,es-MX,es-US,fi,fr,fr-BE,fr-CA,fr-CH,he,hi,id,it,it-CH,ja,ko,ms,nb,nl,nl-BE,pl,pt,pt-PT,ru,sv,th,tr,uk,vi,zh,zh-HK,zh-TW"
        .split(separator: ",").map { Locale.Language(identifier: String($0)) }

    static func catalog(_ identifiers: String) -> LanguageCatalog {
        LanguageCatalog(
            supported: identifiers.split(separator: ",").map { Locale.Language(identifier: String($0)) },
            locale: portuguese
        )
    }

    @Test func englishVariantsAreOneEntry() {
        let catalog = Self.catalog("en,en-AU,en-GB,en-IN")
        #expect(catalog.entries.map(\.tag) == ["en"])
        #expect(catalog.entries.first?.name == "Inglês")
        #expect(catalog.entries.first?.systemLanguage.minimalIdentifier == "en")
    }

    @Test func portugueseStaysApart() {
        let catalog = Self.catalog("pt,pt-PT")
        #expect(catalog.entries.map(\.tag) == ["pt-BR", "pt-PT"])
        #expect(catalog.entries.map(\.name) == ["Português (Brasil)", "Português (Portugal)"])
        #expect(catalog.systemLanguage(for: "pt-BR")?.minimalIdentifier == "pt")
        #expect(catalog.systemLanguage(for: "pt-PT")?.minimalIdentifier == "pt-PT")
    }

    @Test func chineseStaysApartByScript() {
        let catalog = Self.catalog("zh,zh-HK,zh-TW")
        #expect(catalog.entries.map(\.tag) == ["zh-Hans", "zh-Hant"])
        #expect(catalog.entries.map(\.name) == ["Chinês (simplificado)", "Chinês (tradicional)"])
        #expect(catalog.systemLanguage(for: "zh-Hans")?.minimalIdentifier == "zh")
        #expect(catalog.systemLanguage(for: "zh-Hant")?.minimalIdentifier == "zh-TW")
    }

    @Test func arabicWithoutAPlainVariantTakesTheFirst() {
        let catalog = Self.catalog("ar-AE,ar-SA")
        #expect(catalog.entries.map(\.tag) == ["ar"])
        #expect(catalog.entries.first?.name == "Árabe")
        #expect(catalog.systemLanguage(for: "ar")?.minimalIdentifier == "ar-AE")
    }

    @Test func underscoreFormatGivesTheSameTags() {
        let catalog = Self.catalog("en_US,en_GB,pt_BR,zh_CN,zh_TW")
        #expect(Set(catalog.entries.map(\.tag)) == ["en", "pt-BR", "zh-Hans", "zh-Hant"])
    }

    /// 25 language codes, plus the second Portuguese and the second Chinese. The plan's example said
    /// 31; counting the 47 identifiers by the same rule gives 27 (reported in the S1 build).
    @Test func the47SystemLanguagesGive27Entries() {
        let catalog = LanguageCatalog(supported: Self.system47, locale: Self.portuguese)
        #expect(catalog.entries.count == 27)
        #expect(Set(catalog.entries.map(\.tag)).count == 27)
    }

    @Test func sortedByNameIgnoringAccents() {
        let catalog = LanguageCatalog(supported: Self.system47, locale: Self.portuguese)
        let names = catalog.entries.map(\.name)
        #expect(names.first == "Alemão")
        #expect(names.firstIndex(of: "Árabe")! < names.firstIndex(of: "Chinês (simplificado)")!)
        #expect(names.firstIndex(of: "Inglês")! < names.firstIndex(of: "Italiano")!)
        #expect(names.firstIndex(of: "Português (Brasil)")! + 1 == names.firstIndex(of: "Português (Portugal)")!)
    }

    // Criterion 8
    @Test(arguments: [("en-BR", "en"), ("pt-BR", "pt-BR"), ("pt-PT", "pt-PT"), ("ca", nil)] as [(String, String?)])
    func nativeStartsWithTheSystemLanguage(system: String, tag: String?) {
        let catalog = LanguageCatalog(supported: Self.system47, locale: Self.portuguese)
        #expect(catalog.entry(matching: Locale.Language(identifier: system))?.tag == tag)
    }

    // Criterion 7
    @Test func studyOptionsLeaveOutTheNativeAndUnsupportedPairs() async {
        let catalog = Self.catalog("en,de,pt,pt-PT,ja")
        let unsupportedTargets: Set<String> = ["ja"]
        let unsupportedSources: Set<String> = ["de"]
        let capabilities = LanguageCapabilities(
            translationStatus: { direction in
                if unsupportedTargets.contains(direction.target.minimalIdentifier) { return .unsupported }
                if unsupportedSources.contains(direction.source.minimalIdentifier) { return .unsupported }
                return direction.source.minimalIdentifier == "pt-PT" ? .supported : .installed
            },
            voiceLanguages: { [] }
        )
        let native = catalog.entry(for: "pt-BR")!
        let options = await catalog.studyOptions(native: native, capabilities: capabilities)
        // ja: native → ja unsupported; de: de → native unsupported; pt-PT: supported counts.
        #expect(options.map(\.tag) == ["en", "pt-PT"])
    }
}
