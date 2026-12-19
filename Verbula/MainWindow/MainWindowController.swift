import AppKit
import Capabilities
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
    private var window: NSWindow?

    init(
        store: HistoryStore,
        storeFolder: URL,
        languages: StudyLanguages,
        manageLanguages: @escaping () -> Void,
        emptyActions: HistoryEmptyActions,
        words: HistoryWords
    ) {
        self.store = store
        self.storeFolder = storeFolder
        self.languages = languages
        self.manageLanguages = manageLanguages
        self.emptyActions = emptyActions
        self.words = words
    }

    /// P0 "Histórico" (⌘Y).
    func showHistory() {
        let window = self.window ?? makeWindow()
        self.window = window
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        if !window.isVisible { window.center() }
        window.makeKeyAndOrderFront(nil)
        words.watchEscape(in: window)
    }

    func windowWillClose(_ notification: Notification) {
        words.close()
        words.stopWatchingEscape()
        NSApp.setActivationPolicy(.accessory)
    }

    private func makeWindow() -> NSWindow {
        let hosting = NSHostingController(
            rootView: MainWindowView(
                store: store,
                storeFolder: storeFolder,
                languages: languages,
                manageLanguages: manageLanguages,
                emptyActions: emptyActions,
                words: words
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
