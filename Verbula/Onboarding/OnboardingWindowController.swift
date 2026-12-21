import AppKit
import Capabilities
import Capture
import Study
import SwiftUI
import Translate

/// The onboarding window (criteria 1, 2): fixed 620×460, centred and key, the content under a
/// transparent title bar. One window at a time; `show(mode:)` brings it forward if it is open.
@MainActor
final class OnboardingWindowController: NSObject, NSWindowDelegate {
    private let languages: StudyLanguages
    private let capabilities: LanguageCapabilities
    /// O6 saves the first word here (criterion 49).
    private let vocabulary: Vocabulary
    private let featureSources: PairFeatures.Sources
    private let loginItems: LoginItemRule
    /// 3a criterion 42: O5 stores the daily reminder through it (set by `AppShell`).
    var reminder: ReminderScheduler?
    /// The language catalog for O2 (read once by `AppShell`).
    var loadCatalog: @MainActor () async -> LanguageCatalog = {
        LanguageCatalog(supported: [], locale: LanguageNames.interfaceLocale)
    }
    /// Called when the onboarding ends ("Concluir" or "Pular" on O5 without O6; "Salvar e concluir",
    /// "Concluir" or "Pular" on O6), before the window closes. Marks the onboarding completed and
    /// starts the app as in 1b (criteria 25, 51).
    var onFinish: @MainActor (OnboardingMode, OnboardingEnd) -> Void = { _, _ in }
    /// The open onboarding window, from `show(mode:)` until it closes, minimized or not (criterion 22).
    private var presence = OnboardingWindowPresence<NSWindow>()
    private var window: NSWindow? { presence.window }
    private var model: OnboardingModel?
    /// Set when the onboarding ended, so closing the window does not quit the app.
    private var finished = false

    init(
        languages: StudyLanguages,
        capabilities: LanguageCapabilities,
        vocabulary: Vocabulary,
        featureSources: PairFeatures.Sources,
        loginItems: LoginItemRule
    ) {
        self.languages = languages
        self.capabilities = capabilities
        self.vocabulary = vocabulary
        self.featureSources = featureSources
        self.loginItems = loginItems
    }

    /// The first-run onboarding is open, minimized included: shortcuts, Services and P0 only bring
    /// it forward (criterion 22).
    var isFirstRunOpen: Bool {
        presence.isFirstRunOpen
    }

    /// The step of the open window, `nil` when closed.
    var currentStep: OnboardingStep? {
        window == nil ? nil : model?.step
    }

    /// The onboarding as `OnboardingShortcutRule` sees it (criteria 20-22, 49).
    var shortcutState: OnboardingShortcutRule.Onboarding {
        presence.state(onShortcuts: currentStep == .shortcuts)
    }

    /// O4 "Experimente agora": `action` was pressed (criteria 20, 21).
    func shortcutTried(_ action: ShortcutAction) {
        model?.shortcutTried(action)
    }

    /// Opens the onboarding on O1, or brings the open one forward.
    func show(mode: OnboardingMode) {
        guard presence.canOpen else {
            bringForward()
            return
        }
        finished = false
        let model = OnboardingModel(
            mode: mode,
            languages: languages,
            capabilities: capabilities,
            vocabulary: vocabulary,
            featureSources: featureSources,
            loginItems: loginItems,
            reminder: reminder,
            loadCatalog: { [weak self] in
                await self?.loadCatalog() ?? LanguageCatalog(supported: [], locale: LanguageNames.interfaceLocale)
            },
            onFinish: { [weak self] end in self?.finish(mode: mode, end: end) }
        )
        self.model = model
        let window = makeWindow()
        let hosting = NSHostingView(rootView: OnboardingView(model: model))
        hosting.sceneBridgingOptions = []
        // The window keeps its fixed frame; the hosting view must not grow it by the title bar.
        hosting.sizingOptions = []
        window.contentView = hosting
        // The whole window is 620×460, title bar included (`.ob-a`); with a full-size content view
        // the content fills the frame.
        window.setFrame(NSRect(origin: .zero, size: OnboardingView.size), display: false)
        presence.opened(window, firstRun: mode == .firstRun)
        window.center()
        bringForward()
    }

    /// P0 "Continuar a configuração…", a shortcut or Services while the first run is open.
    func bringForward() {
        guard let window else { return }
        NSApp.activate()
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
    }

    private func finish(mode: OnboardingMode, end: OnboardingEnd) {
        finished = true
        onFinish(mode, end)
        window?.close()
    }

    // MARK: NSWindowDelegate

    /// Criterion 2 (AD-050): closing the first-run onboarding before it ends quits the app, without
    /// marking it completed. In the review mode it only closes.
    func windowWillClose(_ notification: Notification) {
        guard presence.closed(notification.object as? NSWindow) else { return }
        let quits = model?.mode == .firstRun && !finished
        model?.windowWillClose()
        model = nil
        if quits { NSApp.terminate(nil) }
    }

    // MARK: Window

    private func makeWindow() -> NSWindow {
        let window = OnboardingWindow(
            contentRect: NSRect(origin: .zero, size: OnboardingView.size),
            styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.title = String(localized: "Boas-vindas ao Verbula")
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.standardWindowButton(.zoomButton)?.isEnabled = false
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenNone]
        window.delegate = self
        return window
    }
}

/// Verbula is a menu bar app without a visible main menu, so ⌘W and ⌘Q are handled here (criterion 2).
private final class OnboardingWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags == .command {
            switch event.charactersIgnoringModifiers {
            case "w":
                performClose(nil)
                return true
            case "q":
                NSApp.terminate(nil)
                return true
            default:
                break
            }
        }
        return super.performKeyEquivalent(with: event)
    }
}
