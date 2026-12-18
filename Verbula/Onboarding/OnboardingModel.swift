import Capabilities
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

/// How O5 ended (criterion 25). S2 applies the login item on `.completed` only.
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

    @ObservationIgnored let languages: StudyLanguages
    @ObservationIgnored let capabilities: LanguageCapabilities
    @ObservationIgnored private let loadCatalog: @MainActor () async -> LanguageCatalog
    @ObservationIgnored private let onFinish: @MainActor (OnboardingEnd) -> Void
    @ObservationIgnored private var optionsTask: Task<Void, Never>?
    @ObservationIgnored private var isLoading = false

    init(
        mode: OnboardingMode,
        languages: StudyLanguages,
        capabilities: LanguageCapabilities,
        loadCatalog: @escaping @MainActor () async -> LanguageCatalog,
        onFinish: @escaping @MainActor (OnboardingEnd) -> Void
    ) {
        self.mode = mode
        self.languages = languages
        self.capabilities = capabilities
        self.loadCatalog = loadCatalog
        self.onFinish = onFinish
        self.flow = OnboardingFlow(nativeTag: nil)
    }

    /// Reads the catalog and starts O2 with the native in the system language (criteria 5, 8).
    /// Only the first call does anything.
    func load() async {
        guard catalog == nil, !isLoading else { return }
        isLoading = true
        let catalog = await loadCatalog()
        self.catalog = catalog
        let system = Locale.preferredLanguages.first.map(Locale.Language.init(identifier:)) ?? Locale.current.language
        flow = OnboardingFlow(nativeTag: catalog.entry(matching: system)?.tag)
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

    // MARK: Footer

    /// "Continuar" (or "Concluir" on O5). On O2 it saves the pair first (criterion 10).
    func next() {
        guard flow.canContinue else { return }
        if flow.step == .languages, let native = flow.nativeTag, let study = flow.studyTag {
            languages.choose(native: native, study: study)
        }
        if flow.isLastStep {
            onFinish(.completed)
        } else {
            flow.advance()
        }
    }

    /// "Pular" (O3–O5): O3 and O4 move on without doing anything (criterion 17); O5 finishes
    /// without touching the login item (criterion 25).
    func skip() {
        if flow.isLastStep {
            onFinish(.skipped)
        } else {
            flow.advance()
        }
    }

    func back() {
        flow.back()
    }
}
