import Capabilities
import Capture
import Foundation
import Observation
import Study
import Translate

/// How the onboarding was opened.
enum OnboardingMode {
    /// Criteria 1, 2: first launch (or no active study language, criterion 58). Closing quits the app.
    case firstRun
    /// A1 "Rever o onboarding" (S4): closing only closes the window.
    case review
}

/// How O5 ended (criterion 25). The login item is applied on `.completed` only. With O6, O5's
/// "Continuar" or "Pular" decides it, and the onboarding ends on O6 (criteria 49-51).
enum OnboardingEnd {
    /// "Concluir" (or "Continuar" before O6).
    case completed
    /// "Pular": leaves the login item as it is.
    case skipped
}

/// State of the onboarding window: the navigation rules of `OnboardingFlow` (VerbulaKit) plus what
/// each step needs from the app (the language catalog, the study options, the study languages).
/// Each step view reads it; the container (`OnboardingView`) draws the footer from it.
@MainActor @Observable
final class OnboardingModel {
    let mode: OnboardingMode
    private(set) var flow: OnboardingFlow
    /// `nil` until the system list is read.
    private(set) var catalog: LanguageCatalog?
    /// Criterion 7: study languages that form a supported pair with the chosen native.
    private(set) var studyOptions: [LanguageCatalog.Entry] = []
    /// O3: what works in the active pair (criteria 13, 14); `nil` while it is read.
    private(set) var features: PairFeatures?
    /// O4: the last shortcut pressed in "Experimente agora" (criteria 20, 21).
    private(set) var triedShortcut: ShortcutAction?
    /// O6 while it is on screen (criteria 47-52).
    private(set) var firstTranslation: FirstTranslationModel?
    /// O5 "Abrir ao iniciar a sessão" (criterion 24): the release/Dev default on the first run, the
    /// system's state in the review mode. Applied only by "Concluir" (criteria 25, 27).
    var opensAtLogin: Bool
    /// O5 "Lembrete diário de revisão" (3a criteria 34, 42): off on the first run (door 4 default),
    /// the stored switch in the review mode. Stored only by "Concluir", which then asks for the
    /// permission if it is on (criterion 35).
    var remindsDaily: Bool

    @ObservationIgnored let languages: StudyLanguages
    @ObservationIgnored let capabilities: LanguageCapabilities
    @ObservationIgnored private let vocabulary: Vocabulary
    @ObservationIgnored private let speech = SpeechController()
    @ObservationIgnored private let featureSources: PairFeatures.Sources
    @ObservationIgnored private let loginItems: LoginItemRule
    /// 3a: stores the O5 reminder switch (`nil` leaves it as it is).
    @ObservationIgnored private let reminder: ReminderScheduler?
    @ObservationIgnored private let loadCatalog: @MainActor () async -> LanguageCatalog
    @ObservationIgnored private let onFinish: @MainActor (OnboardingEnd) -> Void
    @ObservationIgnored private var optionsTask: Task<Void, Never>?
    @ObservationIgnored private var isLoading = false
    /// Criterion 51: the review O2 is saving a native change; "Continuar" waits for it.
    @ObservationIgnored private var isSavingPair = false
    /// What the first-run O2 chose so far, so a later pick replaces it (F2 of the review).
    @ObservationIgnored private var picks = OnboardingPicks()
    /// How the author left O5 when O6 follows: "Continuar" (`.completed`) or "Pular" (`.skipped`).
    @ObservationIgnored private var menuBarEnd = OnboardingEnd.completed

    init(
        mode: OnboardingMode,
        languages: StudyLanguages,
        capabilities: LanguageCapabilities,
        vocabulary: Vocabulary,
        featureSources: PairFeatures.Sources,
        loginItems: LoginItemRule,
        reminder: ReminderScheduler?,
        loadCatalog: @escaping @MainActor () async -> LanguageCatalog,
        onFinish: @escaping @MainActor (OnboardingEnd) -> Void
    ) {
        self.mode = mode
        self.languages = languages
        self.capabilities = capabilities
        self.vocabulary = vocabulary
        self.featureSources = featureSources
        self.loginItems = loginItems
        self.reminder = reminder
        self.remindsDaily = switch mode {
        case .firstRun: ReviewSettings.Default.reminderIsOn
        case .review: reminder?.isOn ?? ReviewSettings.Default.reminderIsOn
        }
        self.opensAtLogin = switch mode {
        case .firstRun: LoginItemRule.defaultOn(bundleIdentifier: Bundle.main.bundleIdentifier)
        case .review: loginItems.isOn
        }
        self.loadCatalog = loadCatalog
        self.onFinish = onFinish
        self.flow = OnboardingFlow(nativeTag: nil)
    }

    /// Reads the catalog and starts O2 with the native in the system language (criteria 5, 8), or
    /// on the active pair in the review mode (criterion 48). Only the first call does anything.
    func load() async {
        guard catalog == nil, !isLoading else { return }
        isLoading = true
        let catalog = await loadCatalog()
        self.catalog = catalog
        if mode == .review, let active = languages.active {
            flow = OnboardingFlow(nativeTag: active.nativeLanguage, studyTag: active.studyLanguage)
        } else {
            let system = Locale.preferredLanguages.first.map(Locale.Language.init(identifier:)) ?? Locale.current.language
            flow = OnboardingFlow(nativeTag: catalog.entry(matching: system)?.tag)
        }
        refreshStudyOptions()
    }

    var step: OnboardingStep { flow.step }

    // MARK: O2

    func chooseNative(_ tag: String?) {
        flow.chooseNative(tag)
        refreshStudyOptions()
    }

    func chooseStudy(_ tag: String?) {
        flow.chooseStudy(tag)
    }

    func entry(for tag: String?) -> LanguageCatalog.Entry? {
        tag.flatMap { catalog?.entry(for: $0) }
    }

    private func refreshStudyOptions() {
        optionsTask?.cancel()
        guard let catalog, let native = entry(for: flow.nativeTag) else {
            studyOptions = []
            return
        }
        let capabilities = capabilities
        optionsTask = Task { [weak self] in
            let options = await catalog.studyOptions(native: native, capabilities: capabilities)
            guard !Task.isCancelled, let self, self.flow.nativeTag == native.tag else { return }
            self.studyOptions = options
            self.flow.keepStudy(in: Set(options.map(\.tag)))
        }
    }

    // MARK: O3

    /// Reads (again) what works in the active pair (criteria 14, 15).
    func refreshFeatures() async {
        guard let pair = languages.activePair else {
            features = nil
            return
        }
        let read = await PairFeatures.read(pair: pair, capabilities: capabilities, sources: featureSources)
        guard languages.activePair == pair else { return }
        features = read
        // Criterion 46 (Q15): O6 only while the pair's translation is "Disponível".
        flow.translationRead(read.translation, native: LanguageTag.canonical(pair.native), study: LanguageTag.canonical(pair.study))
    }

    // MARK: O4

    /// A shortcut was pressed while O4 is on screen (criteria 20, 21).
    func shortcutTried(_ action: ShortcutAction) {
        triedShortcut = action
    }

    // MARK: Footer

    /// "Continuar"/"Concluir" is enabled: O6's "Concluir" only when the highlighted word is saved
    /// with its sentence already (criteria 47, 52).
    var canContinue: Bool {
        if flow.step == .firstTranslation { return firstTranslation?.contextSaved ?? false }
        return flow.canContinue
    }

    /// "Continuar" (or "Concluir" on the last step). On O2 it saves the pair first (criterion 10).
    func next() {
        guard flow.canContinue, !isSavingPair else { return }
        if flow.step == .languages, let native = flow.nativeTag, let study = flow.studyTag {
            if mode == .review, let catalog, languages.active?.nativeLanguage != native {
                // Criterion 51: a new native also carries the study languages over (criterion 38).
                isSavingPair = true
                let capabilities = capabilities
                Task { [weak self] in
                    guard let self else { return }
                    await self.languages.choose(native: native, study: study) { native, study in
                        await catalog.pairSupported(native: native, study: study, capabilities: capabilities)
                    }
                    self.isSavingPair = false
                    self.advance()
                }
                return
            }
            if mode == .firstRun {
                languages.choose(native: native, study: study, picks: &picks)
            } else {
                languages.choose(native: native, study: study)
            }
        }
        if flow.step == .firstTranslation {
            // Criterion 52: the word is saved already; in the review mode this only closes (AD-050).
            guard canContinue else { return }
            end(menuBarEnd)
        } else if flow.isLastStep {
            end(.completed)
        } else {
            if flow.step == .menuBar { menuBarEnd = .completed }
            advance()
        }
    }

    /// "Pular" (O3–O6): O3 and O4 move on without doing anything (criterion 17); O5 without O6
    /// finishes without touching the login item (criterion 25); O6 finishes without saving (criterion 50).
    func skip() {
        if flow.step == .firstTranslation {
            end(menuBarEnd)
        } else if flow.isLastStep {
            end(.skipped)
        } else {
            if flow.step == .menuBar { menuBarEnd = .skipped }
            advance()
        }
    }

    /// Criterion 50: "Voltar" on O6 goes back to O5 and drops the card.
    func back() {
        leaveFirstTranslation()
        flow.back()
    }

    /// The window is closing: nothing of O6 stays open.
    func windowWillClose() {
        leaveFirstTranslation()
    }

    private func advance() {
        flow.advance()
        guard flow.step == .firstTranslation else { return }
        // Criterion 47: O6 in the study language chosen in O2, translated to its native.
        guard let active = languages.active,
              let pair = languages.activePair,
              let first = FirstTranslation.sentence(forStudy: active.studyLanguage) else {
            end(menuBarEnd)
            return
        }
        firstTranslation = FirstTranslationModel(
            first: first,
            pair: pair,
            studyLanguageID: active.id,
            vocabulary: vocabulary,
            speech: speech,
            capabilities: capabilities,
            // Criteria 49, 51: saved, the onboarding ends.
            onSaved: { [weak self] in
                guard let self else { return }
                self.end(self.menuBarEnd)
            }
        )
    }

    private func leaveFirstTranslation() {
        firstTranslation?.stop()
        firstTranslation = nil
    }

    /// The onboarding ends (criteria 25, 51): the login item and (3a criterion 42) the daily
    /// reminder as O5 left them, then the app's finish.
    private func end(_ how: OnboardingEnd) {
        leaveFirstTranslation()
        loginItems.onboardingEnded(concluded: how == .completed, switchOn: opensAtLogin)
        if let on = ReminderSwitch.onboardingEnded(concluded: how == .completed, switchOn: remindsDaily) {
            reminder?.setOn(on)
        }
        onFinish(how)
    }
}
