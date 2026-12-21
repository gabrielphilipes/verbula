import AppKit
import Capabilities
import Capture
import Observation
import os
import Study
import SwiftData
import Translate

/// Door 1: wires the menu bar item, the global shortcuts (through `Triggers`) and the P1 panel to the
/// `VerbulaKit` rules.
/// Owns the single translation provider and controller of the app.
@MainActor
final class AppShell {
    private let provider: AppleTranslationProvider
    private let controller: TranslationController
    private let panel: PanelController
    private let statusItem: StatusItemController
    private let triggers: Triggers
    private let history: HistoryStore
    /// History entry point (criteria 21, 39): call `historyRecorder.recordCurrent()` whenever the
    /// P1 translation should be kept - P1 closing, the copy action, app quit / session end.
    let historyRecorder: HistoryRecorder
    private let mainWindow: MainWindowController
    private let settings: SettingsWindowController
    /// The study languages and the active pair (AD-056).
    private let studyLanguages: StudyLanguages
    /// Phase 3a: the "para hoje" counter, the review clock and the A4 settings (criteria 18–22).
    let reviews: ReviewCenter
    /// Phase 3a S5: the daily reminder and the notification delegate (criteria 34–42). Its
    /// `onOpenReview` opens the main window on Review (criterion 41).
    let reminder: ReminderScheduler
    private let progress: OnboardingProgress
    private let onboarding: OnboardingWindowController
    /// The system's translation languages, read once at launch (door 2).
    private var catalogTask: Task<LanguageCatalog, Never>?

    init() {
        let historyURL = HistoryStoreLocation.storeURL(
            home: FileManager.default.homeDirectoryForCurrentUser,
            bundleIdentifier: Bundle.main.bundleIdentifier
        )
        // 3b criterion 20b: a compaction a failed erase left owed runs before anything reads the store.
        StoreCompactor(storeURL: historyURL).runPending(defaults: .standard)
        let container = Self.makeHistoryContainer(url: historyURL)
        let history = HistoryStore(container: container)
        let studyLanguages = StudyLanguages(container: container, defaults: .standard)
        // Criterion 58: the active language is checked once, before anything reads the pair.
        studyLanguages.resolveActive()
        let provider = AppleTranslationProvider()
        let controller = TranslationController(
            pair: studyLanguages.activePair ?? Self.placeholderPair,
            provider: provider,
            detector: DirectionDetector()
        )
        let vocabulary = Vocabulary(container: container)
        let reviews = ReviewCenter(vocabulary: vocabulary, studyLanguages: studyLanguages)
        // The notification delegate is set here, before launching ends (criterion 41).
        let reminder = ReminderScheduler(reviews: reviews)
        let panel = PanelController(controller: controller, provider: provider, vocabulary: vocabulary)
        let recorder = HistoryRecorder(controller: controller, store: history)
        // Phase 2a: a card saves in the study language the panel translates with (Must never
        // "Palavra no idioma errado") and closes before a pair change empties the panel (criterion 26).
        panel.words.context = { (studyLanguages.active?.id, recorder.source) }
        controller.onWillEmptyForNewPair = { panel.closeWordCard() }
        let gate = PermissionGate(checker: SystemPermissions(), memory: UserDefaultsPromptMemory())
        let prompts = PermissionPromptController(gate: gate, system: SystemPermissions())
        let triggers = Triggers(panel: panel, gate: gate, prompts: prompts)
        panel.onWillClose = {
            recorder.recordCurrent()
            triggers.pasteboardWrittenOrPanelClosed()
        }
        panel.onDidCopy = {
            recorder.recordCurrent()
            triggers.pasteboardWrittenOrPanelClosed()
        }
        panel.onFieldWritesPasteboard = { triggers.pasteboardWrittenOrPanelClosed() }
        panel.onSourceChanged = { recorder.source = $0 }
        panel.onWillLeaveCapture = { recorder.recordCurrent() }
        panel.onCaptureAgain = { triggers.captureScreen() }
        let loginItems = LoginItemRule(service: SystemLoginItemService())
        let languagesSettings = LanguagesSettingsModel(
            languages: studyLanguages,
            vocabulary: vocabulary,
            capabilities: controller.capabilities,
            featureSources: .app,
            reviews: reviews
        )
        let dataSettings = DataSettingsModel(vocabulary: vocabulary, languages: studyLanguages, container: container)
        let settings = SettingsWindowController(
            gate: gate,
            system: SystemPermissions(),
            loginItems: loginItems,
            languages: languagesSettings,
            reviews: reviews,
            data: dataSettings
        )
        let mainWindow = MainWindowController(
            store: history,
            storeFolder: historyURL.deletingLastPathComponent(),
            languages: studyLanguages,
            manageLanguages: { settings.show(tab: .languages) },
            emptyActions: HistoryEmptyActions(
                translate: { triggers.openPanel() },
                translateSelection: { triggers.translateSelectionOfPreviousApp() },
                captureScreen: { triggers.captureScreen() },
                capture: triggers.captureAvailability
            ),
            // 2a criterion 36: J4 saves in the active study language, the one its list shows.
            words: HistoryWords(
                vocabulary: vocabulary,
                capabilities: controller.capabilities,
                studyLanguageID: { studyLanguages.active?.id }
            ),
            // 2b S1: the J2 reads the vocabulary P2 saves to, so it refreshes on every save.
            vocabulary: vocabulary,
            capabilities: controller.capabilities,
            reviews: reviews
        )
        // 3b S4 (criteria 19-22, 20b): "Apagar tudo" erases, the open J1 session and J2 edit end,
        // and the file is compacted; counters, marks and the reminder follow `vocabulary.revision`.
        let compactor = StoreCompactor(container: container)
        dataSettings.eraseAll = {
            try StoreEraser.eraseAll(vocabulary: vocabulary, history: history)
            mainWindow.dataWasErased()
            await compactor.compactAfterErase(defaults: .standard)
        }
        self.provider = provider
        self.controller = controller
        self.panel = panel
        self.history = history
        self.historyRecorder = recorder
        self.mainWindow = mainWindow
        self.settings = settings
        self.triggers = triggers
        self.studyLanguages = studyLanguages
        self.reviews = reviews
        self.reminder = reminder
        self.progress = OnboardingProgress(defaults: .standard)
        let onboarding = OnboardingWindowController(
            languages: studyLanguages,
            capabilities: controller.capabilities,
            vocabulary: vocabulary,
            featureSources: .app,
            loginItems: loginItems
        )
        // 3a criterion 42: O5 stores the reminder when the onboarding is concluded.
        onboarding.reminder = reminder
        // 3a criterion 41: clicking the reminder opens the J1.
        reminder.onOpenReview = { mainWindow.showReview() }
        self.onboarding = onboarding
        self.statusItem = StatusItemController(
            onTranslate: { triggers.openPanel() },
            onTranslateSelection: { triggers.translateSelectionFromMenu() },
            onReview: { mainWindow.showReview() },
            reviewCount: { reviews.dueTodayCount },
            onHistory: { mainWindow.showHistory() },
            onVocabulary: { mainWindow.showVocabulary() },
            onCapture: { triggers.captureScreen() },
            onSettings: { settings.show() },
            onContinueSetup: { onboarding.bringForward() },
            onChooseLanguage: { studyLanguages.activate($0) },
            onManageLanguages: { settings.show(tab: .languages) }
        )
        let statusItem = self.statusItem
        #if DEBUG
        // 2a S7 (criteria 38, 39), 2b S7 (criterion 54): Dev build only, through the panel's vocabulary so P1 marks refresh.
        statusItem.onSeedSampleVocabulary = {
            guard let active = studyLanguages.active, let pair = studyLanguages.activePair else { return }
            let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "io.github.gabrielphilipes.verbula", category: "vocabulary")
            do {
                let result = try SampleVocabulary.seed(into: vocabulary, studyLanguageID: active.id, pair: pair)
                logger.info("Sample vocabulary: added \(result.added.count), skipped \(result.skipped.count)")
            } catch {
                logger.error("Sample vocabulary failed: \(String(describing: error), privacy: .public)")
            }
        }
        #endif
        triggers.captureAvailability.onChange = { statusItem.setCaptureAvailable($0) }
        // AD-051, criteria 20-22, 49: while the onboarding is open, `OnboardingShortcutRule` decides
        // what a shortcut or Services does, before anything reads the selection or the screen.
        triggers.intercept = { action in
            switch OnboardingShortcutRule.decide(action, onboarding: onboarding.shortcutState) {
            case .passThrough:
                return false
            case .bringForward:
                onboarding.bringForward()
            case .openPanelAndConfirm:
                triggers.openPanel()
                onboarding.shortcutTried(.openPanel)
            case .confirm:
                if let action { onboarding.shortcutTried(action) }
            }
            return true
        }
        // Criterion 48: A1 "Abrir…" opens the onboarding in the review mode (closing only closes, 49).
        settings.general.onReviewOnboarding = { onboarding.show(mode: .review) }
        // 2b criterion 53: "seis"/"cinco passos" by the active study language.
        settings.general.activeStudyTag = { studyLanguages.active?.studyLanguage }
        // 3a criteria 18, 34–36: the counter and reminder switches of A1.
        settings.general.reviews = reviews
        settings.general.reminder = reminder
        onboarding.onFinish = { [weak self] mode, end in self?.onboardingFinished(mode: mode, end: end) }
        onboarding.loadCatalog = { [weak self] in
            await self?.catalog() ?? LanguageCatalog(supported: [], locale: LanguageNames.interfaceLocale)
        }
        languagesSettings.loadCatalog = { [weak self] in
            await self?.catalog() ?? LanguageCatalog(supported: [], locale: LanguageNames.interfaceLocale)
        }
        // One path for every change of the active pair (O2, and in S3 P0, the main window and A2).
        studyLanguages.onActivePairChange = { [weak self] pair in
            guard let self, let pair else { return }
            if self.onboarding.isFirstRunOpen {
                // AD-076: the first-run O4 opens P1 and tries ⌃⌥C with the chosen pair; P0 stays
                // "Continuar a configuração…" until O5 ends.
                let changed = self.controller.pair != pair
                self.controller.setPair(pair)
                if changed { self.panel.activePairChanged() }
                self.triggers.updateCapture(for: pair)
            } else {
                self.use(pair)
            }
        }
        observeStudyLanguages()
    }

    /// The pair the controller holds before the first-run onboarding chooses one. Nothing translates
    /// with it: until the onboarding is completed P0 has no translate items and shortcuts and
    /// Services only bring the onboarding forward (criterion 22).
    private static let placeholderPair = LanguagePair(
        native: Locale.current.language,
        study: Locale.current.language
    )

    /// P0 "Ajustes…" and ⌘, : on Geral (1c criterion 50).
    func showSettings() {
        settings.show()
    }

    func start() {
        // 3b criterion 17b (H5): what an interrupted full export left in the app's work folder.
        FullExport.removeLeftovers()
        let catalogTask = Task { await LanguageCatalog.system(locale: LanguageNames.interfaceLocale) }
        self.catalogTask = catalogTask
        statusItem.install()
        reviews.start()
        observeReviewCounter()
        reminder.start()
        triggers.registerShortcuts()
        triggers.prepareCapture()
        triggers.registerServices()
        if progress.needsOnboarding(hasActiveLanguage: studyLanguages.active != nil) {
            // Criteria 1, 58: the first-run onboarding; P0 is "Continuar a configuração…" only.
            onboarding.show(mode: .firstRun)
        } else if let pair = studyLanguages.activePair {
            use(pair)
        }
        // Door 2: the system APIs get the variant of the current list (`pt` for `pt-BR`).
        let studyLanguages = studyLanguages
        Task {
            let catalog = await catalogTask.value
            studyLanguages.systemLanguage = { catalog.systemLanguage(for: $0) ?? Locale.Language(identifier: $0) }
        }
    }

    private func catalog() async -> LanguageCatalog {
        if let catalogTask { return await catalogTask.value }
        return await LanguageCatalog.system(locale: LanguageNames.interfaceLocale)
    }

    /// The app works with `pair`: the panel, the capture item and ⌃⌥C, and P0 (1c criteria 11,
    /// 31-35). The completed translation of the old pair is recorded by `setPair` first.
    private func use(_ pair: LanguagePair) {
        let changed = controller.pair != pair
        controller.setPair(pair)
        if changed { panel.activePairChanged() }
        triggers.updateCapture(for: pair)
        isReady = true
        refreshStatusMenu()
    }

    /// Whether the app works with an active pair (P0 complete); false during the first-run onboarding.
    private var isReady = false

    /// P0 lists the study languages (criterion 30); A2 adds and archives languages without changing
    /// the active pair, so the list is observed too.
    private func refreshStatusMenu() {
        guard isReady, let study = StudyMenu(studyLanguages) else { return }
        statusItem.setMode(.ready(study))
    }

    private func observeStudyLanguages() {
        withObservationTracking {
            _ = studyLanguages.entries
            _ = studyLanguages.active
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.refreshStatusMenu()
                self?.observeStudyLanguages()
            }
        }
    }

    /// 3a criterion 18: the menu bar counter follows `ReviewCenter` and the A1 switch.
    private func observeReviewCounter() {
        let reviews = reviews
        let count = withObservationTracking { () -> Int? in
            _ = reviews.settingsRevision
            return reviews.settings.showsMenuBarCounter ? reviews.dueTodayCount : nil
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in self?.observeReviewCounter() }
        }
        statusItem.setDueCount(count)
    }

    /// The onboarding ended (criteria 25, 51): it is completed (version 2) and the app starts as in 1b with the
    /// active pair. The login item was applied by the model ("Concluir" only, criterion 27).
    private func onboardingFinished(mode: OnboardingMode, end: OnboardingEnd) {
        progress.markCompleted()
        if let pair = studyLanguages.activePair { use(pair) }
    }

    /// Doors 5 and 6: explicit store URL per build (never SwiftData's default). If the store cannot
    /// be opened the app keeps working with an in-memory history, the error is logged and J4 warns
    /// that nothing is being saved (`HistoryStore.isPersistent`, frame `j4-nao-salvo`).
    private static func makeHistoryContainer(url: URL) -> ModelContainer {
        do {
            return try HistoryStoreLocation.makeContainer(url: url)
        } catch {
            Logger(subsystem: Bundle.main.bundleIdentifier ?? "io.github.gabrielphilipes.verbula", category: "history")
                .fault("Opening the history store failed: \(error.localizedDescription, privacy: .public)")
            do {
                return try HistoryStoreLocation.makeInMemoryContainer()
            } catch {
                fatalError("In-memory history store failed: \(error)")
            }
        }
    }

}
