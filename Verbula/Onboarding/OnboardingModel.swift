import Capabilities
import Capture
import Foundation
import Observation
import Translate

/// How the onboarding was opened.
enum OnboardingMode {
    /// Criteria 1, 2: first launch (or no active study language, criterion 58). Closing quits the app.
    case firstRun
    /// A1 "Rever o onboarding" (S4): closing only closes the window.
    case review
}

/// How O5 ended (criterion 25). The login item is applied on `.completed` only.
enum OnboardingEnd {
    /// "Concluir".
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
    /// O5 "Abrir ao iniciar a sessão" (criterion 24): the release/Dev default on the first run, the
    /// system's state in the review mode. Applied only by "Concluir" (criteria 25, 27).
    var opensAtLogin: Bool

    @ObservationIgnored let languages: StudyLanguages
    @ObservationIgnored let capabilities: LanguageCapabilities
    @ObservationIgnored private let featureSources: PairFeatures.Sources
    @ObservationIgnored private let loginItems: LoginItemRule
    @ObservationIgnored private let loadCatalog: @MainActor () async -> LanguageCatalog
    @ObservationIgnored private let onFinish: @MainActor (OnboardingEnd) -> Void
    @ObservationIgnored private var optionsTask: Task<Void, Never>?
    @ObservationIgnored private var isLoading = false
    /// Criterion 51: the review O2 is saving a native change; "Continuar" waits for it.
    @ObservationIgnored private var isSavingPair = false
    /// What the first-run O2 chose so far, so a later pick replaces it (F2 of the review).
    @ObservationIgnored private var picks = OnboardingPicks()

    init(
        mode: OnboardingMode,
        languages: StudyLanguages,
        capabilities: LanguageCapabilities,
        featureSources: PairFeatures.Sources,
        loginItems: LoginItemRule,
        loadCatalog: @escaping @MainActor () async -> LanguageCatalog,
        onFinish: @escaping @MainActor (OnboardingEnd) -> Void
    ) {
        self.mode = mode
        self.languages = languages
        self.capabilities = capabilities
        self.featureSources = featureSources
        self.loginItems = loginItems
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
    }

    // MARK: O4

    /// A shortcut was pressed while O4 is on screen (criteria 20, 21).
    func shortcutTried(_ action: ShortcutAction) {
        triedShortcut = action
    }

    // MARK: Footer

    /// "Continuar" (or "Concluir" on O5). On O2 it saves the pair first (criterion 10).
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
                    self.flow.advance()
                }
                return
            }
            if mode == .firstRun {
                languages.choose(native: native, study: study, picks: &picks)
            } else {
                languages.choose(native: native, study: study)
            }
        }
        if flow.isLastStep {
            loginItems.onboardingEnded(concluded: true, switchOn: opensAtLogin)
            onFinish(.completed)
        } else {
            flow.advance()
        }
    }

    /// "Pular" (O3–O5): O3 and O4 move on without doing anything (criterion 17); O5 finishes
    /// without touching the login item (criterion 25).
    func skip() {
        if flow.isLastStep {
            loginItems.onboardingEnded(concluded: false, switchOn: opensAtLogin)
            onFinish(.skipped)
        } else {
            flow.advance()
        }
    }

    func back() {
        flow.back()
    }
}
