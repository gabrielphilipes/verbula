import AppKit
import Capabilities
import Foundation
import Observation
import Study
import Translate

/// State of the A2 Idiomas tab (1c criteria 37-44, 2b criteria 35-42). Every change goes to
/// `StudyLanguages` (or, for "Apagar de vez", `Vocabulary.deleteStudyLanguage`); the active pair
/// reaches the rest of the app only through `StudyLanguages.onActivePairChange` (AD-074).
@MainActor @Observable
final class LanguagesSettingsModel {
    @ObservationIgnored let languages: StudyLanguages
    @ObservationIgnored private let capabilities: LanguageCapabilities
    /// Word counts and "Apagar de vez" (2b criteria 35, 39); its `revision` refreshes the counts.
    @ObservationIgnored private let vocabulary: Vocabulary
    /// The same sources as O3, so O3 and A2 show the same state for a feature (plan Shape).
    @ObservationIgnored private let featureSources: PairFeatures.Sources
    /// 3a criterion 21: "<k> para hoje" of each language, the rule of every other counter.
    @ObservationIgnored private let reviews: ReviewCenter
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
    /// The language "Apagar de vez…" asks about; set, it shows the confirmation (2b criterion 37).
    var pendingDeletion: StudyLanguageEntry?
    /// Shows "Não foi possível apagar. Tente de novo." (2b criterion 42).
    var deletionFailed = false

    init(
        languages: StudyLanguages,
        vocabulary: Vocabulary,
        capabilities: LanguageCapabilities,
        featureSources: PairFeatures.Sources,
        reviews: ReviewCenter
    ) {
        self.languages = languages
        self.vocabulary = vocabulary
        self.capabilities = capabilities
        self.featureSources = featureSources
        self.reviews = reviews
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

    /// 2b criterion 35: the words saved in `language` (one pair of the current native).
    func wordCount(_ language: StudyLanguageEntry) -> Int {
        vocabulary.wordCount(studyLanguageID: language.id)
    }

    /// 3a criterion 21: the cards for today of `language` (`ReviewQueue`, with the A4 limits).
    func dueTodayCount(_ language: StudyLanguageEntry) -> Int {
        reviews.dueTodayCount(studyLanguageID: language.id)
    }

    /// 2b criterion 36 (AD-068): "Apagar de vez…" is disabled for the only language of the list.
    func canDelete(_ language: StudyLanguageEntry) -> Bool {
        languages.canDelete(language.id)
    }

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
            await catalog.pairSupported(native: native, study: study, capabilities: capabilities)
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

    /// 2b criterion 37: "Apagar de vez…" only asks; nothing is deleted until the alert's
    /// "Apagar de vez" (Must never "Apagar sem confirmar").
    func askToDelete(_ language: StudyLanguageEntry) {
        guard canDelete(language) else { return }
        pendingDeletion = language
    }

    /// 2b criterion 38: "Cancelar" or Esc.
    func cancelDeletion() {
        pendingDeletion = nil
    }

    /// 2b criteria 39, 42: the alert's "Apagar de vez". When the deleted row was selected, the
    /// selection goes to the active language (the first of the list when it was the active one).
    func confirmDeletion() {
        guard let language = pendingDeletion else { return }
        pendingDeletion = nil
        let wasSelected = selected?.id == language.id
        do {
            try vocabulary.deleteStudyLanguage(id: language.id, languages: languages)
        } catch {
            deletionFailed = true
            return
        }
        if wasSelected {
            selection = languages.active?.id
            features = nil
        }
    }

    /// Criterion 44: System Settings › Idioma e Região, where the translation languages live.
    func openSystemSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.Localization-Settings.extension") else { return }
        NSWorkspace.shared.open(url)
    }
}
