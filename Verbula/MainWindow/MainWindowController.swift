import AppKit
import Capabilities
import Study
import SwiftUI
import Translate

/// Main window (J4 in phase 1a). While it is open the app shows in the Dock and in ⌘Tab;
/// when it closes the app goes back to the menu bar only (criterion 24).
@MainActor
final class MainWindowController: NSObject, NSWindowDelegate {
    private let store: HistoryStore
    private let storeFolder: URL
    private let languages: StudyLanguages
    /// "Gerenciar idiomas…" of the language menu (criterion 45).
    private let manageLanguages: () -> Void
    private let emptyActions: HistoryEmptyActions
    /// The J4 detail's clickable words and their card (2a criteria 36, 37).
    private let words: HistoryWords
    /// The J2 (2b S1).
    private let vocabulary: Vocabulary
    private let capabilities: LanguageCapabilities
    private let reviews: ReviewCenter
    private let navigation = MainWindowNavigation()
    private var window: NSWindow?
    /// ⌘2 and ⌘Y while the window is key (2b criterion 1).
    private var keyMonitor: Any?

    init(
        store: HistoryStore,
        storeFolder: URL,
        languages: StudyLanguages,
        manageLanguages: @escaping () -> Void,
        emptyActions: HistoryEmptyActions,
        words: HistoryWords,
        vocabulary: Vocabulary,
        capabilities: LanguageCapabilities,
        reviews: ReviewCenter
    ) {
        self.store = store
        self.storeFolder = storeFolder
        self.languages = languages
        self.manageLanguages = manageLanguages
        self.emptyActions = emptyActions
        self.words = words
        self.vocabulary = vocabulary
        self.capabilities = capabilities
        self.reviews = reviews
    }

    /// P0 "Histórico" (⌘Y).
    func showHistory() {
        show(.history)
    }

    /// P0 "Vocabulário" (⌘2, 2b criterion 1).
    func showVocabulary() {
        show(.vocabulary)
    }

    private func show(_ section: MainWindowNavigation.Section) {
        navigation.section = section
        let window = self.window ?? makeWindow()
        self.window = window
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        if !window.isVisible { window.center() }
        window.makeKeyAndOrderFront(nil)
        words.watchEscape(in: window)
        watchSectionKeys(in: window)
    }

    func windowWillClose(_ notification: Notification) {
        words.close()
        words.stopWatchingEscape()
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        NSApp.setActivationPolicy(.accessory)
    }

    /// The P0 key equivalents of the sections that work, inside the window: ⌘2 "Vocabulário" and
    /// ⌘Y "Histórico". P0's own key equivalents only act while its menu is open.
    private func watchSectionKeys(in window: NSWindow) {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self, weak window] event in
            guard let window, event.window === window,
                  event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command
            else { return event }
            let section: MainWindowNavigation.Section
            switch event.charactersIgnoringModifiers {
            case "2": section = .vocabulary
            case "y": section = .history
            default: return event
            }
            MainActor.assumeIsolated { self?.navigation.section = section }
            return nil
        }
    }

    private func makeWindow() -> NSWindow {
        let hosting = NSHostingController(
            rootView: MainWindowView(
                store: store,
                storeFolder: storeFolder,
                languages: languages,
                manageLanguages: manageLanguages,
                emptyActions: emptyActions,
                words: words,
                navigation: navigation,
                vocabulary: vocabulary,
                capabilities: capabilities,
                reviews: reviews
            )
        )
        hosting.sceneBridgingOptions = [.toolbars, .title]
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1000, height: 640),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.contentViewController = hosting
        // The whole window is 1000x640, title bar included, as drawn in the canvas (`.win.main`).
        // With a full-size content view the content size is the frame size.
        window.setFrame(NSRect(x: 0, y: 0, width: 1000, height: 640), display: false)
        window.contentMinSize = NSSize(width: 760, height: 440)
        window.toolbarStyle = .unified
        window.isReleasedWhenClosed = false
        window.setFrameAutosaveName("VerbulaMainWindow")
        window.delegate = self
        return window
    }
}
