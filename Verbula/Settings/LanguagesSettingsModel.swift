import AppKit
import Capabilities
import Foundation
import Observation
import Translate

/// State of the A2 Idiomas tab (1c criteria 37-44). Every change goes to `StudyLanguages`; the
/// active pair reaches the rest of the app only through `StudyLanguages.onActivePairChange` (AD-074).
@MainActor @Observable
final class LanguagesSettingsModel {
    @ObservationIgnored let languages: StudyLanguages
    @ObservationIgnored private let capabilities: LanguageCapabilities
    /// The same sources as O3, so O3 and A2 show the same state for a feature (plan Shape).
    @ObservationIgnored private let featureSources: PairFeatures.Sources
    /// The system's translation languages (door 2), read once by `AppShell`.
    @ObservationIgnored var loadCatalog: @MainActor () async -> LanguageCatalog = {
        LanguageCatalog(supported: [], locale: LanguageNames.interfaceLocale)
    }

    /// `nil` until the system list is read.
    private(set) var catalog: LanguageCatalog?
    /// The row selected in the list; only the features section follows it (criterion 43, Q5).
    private var selection: StudyLanguageEntry.ID?
    /// Features of the selected pair (`PairFeatures`, the O3 rule); `nil` while they are read.
    private(set) var features: PairFeatures?
    /// "+" menu: catalog entries that form a supported pair with the native, minus the list (criterion 40).
    private(set) var addOptions: [LanguageCatalog.Entry] = []
    /// The "+" menu items: `addOptions` without the languages already in the list.
    var languagesToAdd: [LanguageCatalog.Entry] {
        let inList = Set(list.map(\.studyLanguage))
        return addOptions.filter { !inList.contains($0.tag) }
    }
    /// Bumped by `refresh()` so the view reads the features again.
    private(set) var refreshCount = 0

    init(languages: StudyLanguages, capabilities: LanguageCapabilities, featureSources: PairFeatures.Sources) {
        self.languages = languages
        self.capabilities = capabilities
        self.featureSources = featureSources
    }

    /// Canonical tag of the current native (the active language's).
    var native: String? { languages.active?.nativeLanguage }

    /// The not archived study languages of the native, in the order they were added (AD-073).
    var list: [StudyLanguageEntry] {
        native.map { languages.languages(native: $0) } ?? []
    }

    /// The selected row; the active language until another row is chosen.
    var selected: StudyLanguageEntry? {
        let list = list
        return list.first { $0.id == selection } ?? list.first { $0.id == languages.active?.id } ?? list.first
    }

    /// Criterion 42: "−" and "Arquivar" need a second language.
    var canArchive: Bool { list.count > 1 }

    /// Native picker entries; until the catalog is read, just the current native.
    var nativeOptions: [(tag: String, name: String)] {
        if let catalog, !catalog.entries.isEmpty {
            var options = catalog.entries.map { (tag: $0.tag, name: $0.name) }
            if let native, catalog.entry(for: native) == nil {
                options.append((tag: native, name: LanguageNames.name(tag: native)))
            }
            return options
        }
        return native.map { [(tag: $0, name: LanguageNames.name(tag: $0))] } ?? []
    }

    // MARK: Loading

    /// The tab was shown or the window became key again (models downloaded in System Settings).
    func refresh() {
        refreshCount += 1
    }

    func loadCatalogIfNeeded() async {
        guard catalog == nil else { return }
        catalog = await loadCatalog()
    }

    /// Reads the features of the selected pair (criteria 37, 43).
    func loadFeatures() async {
        guard let selected else { features = nil; return }
        let pair = languages.pair(of: selected)
        let states = await PairFeatures.read(pair: pair, capabilities: capabilities, sources: featureSources)
        guard self.selected?.id == selected.id else { return }
        features = states
    }

    /// Reads the "+" options for the current native (criterion 40).
    func loadAddOptions() async {
        await loadCatalogIfNeeded()
        guard let catalog, let native, let nativeEntry = catalog.entry(for: native) else {
            addOptions = []
            return
        }
        let options = await catalog.studyOptions(native: nativeEntry, capabilities: capabilities)
        guard native == self.native else { return }
        addOptions = options
    }

    // MARK: Actions

    /// Criterion 43: only the features section changes; the active language stays.
    func select(_ id: StudyLanguageEntry.ID) {
        guard id != selected?.id else { return }
        selection = id
        features = nil
    }

    /// Criteria 38, 39: changes the native; the selection follows the new active language.
    func changeNative(to tag: String) async {
        await loadCatalogIfNeeded()
        guard let catalog, tag != native else { return }
        let capabilities = capabilities
        let changed = await languages.changeNative(to: tag) { native, study in
            guard let native = catalog.systemLanguage(for: native), let study = catalog.systemLanguage(for: study) else {
                return false
            }
            let pair = LanguagePair(native: native, study: study)
            async let there = capabilities.translationStatus(for: pair.fromNative)
            async let back = capabilities.translationStatus(for: pair.fromStudy)
            return await ![there, back].contains(.unsupported)
        }
        guard changed else { return }
        selection = languages.active?.id
        features = nil
    }

    /// Criterion 40: adds (or unarchives) the language and selects it, without making it active.
    func add(_ entry: LanguageCatalog.Entry) {
        guard let native else { return }
        let added = languages.add(native: native, study: entry.tag)
        selection = added.id
        features = nil
    }

    /// Criteria 41, 42 (AD-053): "−" and "Arquivar" archive the selected language.
    func archiveSelected() {
        guard let selected, languages.archive(selected.id) else { return }
        selection = languages.active?.id
        features = nil
    }

    /// Criterion 44: System Settings › Idioma e Região, where the translation languages live.
    func openSystemSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.Localization-Settings.extension") else { return }
        NSWorkspace.shared.open(url)
    }
}
