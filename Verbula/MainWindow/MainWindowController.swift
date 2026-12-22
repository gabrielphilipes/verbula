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
    /// The J1 (phase 3a): owned here so the key monitor and the view act on one session.
    private let reviewFlow: ReviewFlow
    private let navigation = MainWindowNavigation()
    /// The J3 texts (phase 3c): owned here so they outlive the view and the window (criterion 22).
    private let writing = WritingDocuments()
    /// "Salvar “<palavra>”" of the J3 (3c S5): its translations run in this window.
    private let writingSaver: WritingSaver
    /// The undo stack of the other sections' fields (what the window would make on its own).
    private let windowUndo = UndoManager()
    private var window: NSWindow?
    /// ⌘1, ⌘R, ⌘2 and ⌘Y while the window is key (2b criterion 1, 3a criterion 3), and the J1 keys
    /// (3a criterion 61).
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
        self.reviewFlow = ReviewFlow(reviews: reviews)
        self.writingSaver = WritingSaver(vocabulary: vocabulary)
    }

    /// P0 "Revisar" (⌘R), ⌘1 and the reminder (3a criteria 3, 41): the J1 of the active language.
    func showReview() {
        show(.review)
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

    /// 3b criterion 22: after "Apagar todos os dados" an open J1 focus session ends (J1 shows its
    /// empty start, AD-117) and the J4 word card closes. An open J2 edit drops its draft without
    /// saving on its own: its word left the list (`VocabularyView`). 3c criterion 23: the J3 texts,
    /// their undo and the drafts go too.
    func dataWasErased() {
        reviewFlow.exit()
        words.close()
        writingSaver.cancel()
        writing.eraseAll()
    }

    /// 3c criteria 10, 19, 22, 35 (review finding 1): while the J3 shows, ⌘Z undoes in its text
    /// wherever the focus is (the inspector's buttons included), not only in the editor.
    func windowWillReturnUndoManager(_ window: NSWindow) -> UndoManager? {
        guard navigation.section == .writing, let document = writing.activeDocument else { return windowUndo }
        return document.undoManager
    }

    func windowWillClose(_ notification: Notification) {
        // A focus session never outlives the window: reopening shows the J1 start with the current queue.
        reviewFlow.exit()
        words.close()
        // 3c criterion 31: a save waiting for its translations is cancelled; nothing is saved.
        writingSaver.cancel()
        words.stopWatchingEscape()
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        NSApp.setActivationPolicy(.accessory)
    }

    /// The P0 key equivalents of the sections that work, inside the window: ⌘1 and ⌘R "Revisão",
    /// ⌘2 "Vocabulário" and ⌘Y "Histórico". P0's own key equivalents only act while its menu is open.
    /// Without a modifier, the J1 keys go to `ReviewFlow` (3a criterion 61).
    private func watchSectionKeys(in window: NSWindow) {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self, weak window] event in
            guard let window, event.window === window else { return event }
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if flags == .command {
                let section: MainWindowNavigation.Section
                switch event.charactersIgnoringModifiers {
                case "1", "r": section = .review
                case "2": section = .vocabulary
                case "y": section = .history
                default: return event
                }
                MainActor.assumeIsolated { self?.navigation.section = section }
                return nil
            }
            // Only an editable text view (a field editor of the J2 search or edit fields, a text editor)
            // keeps the keys; the selectable J1 sentence and meaning (`.textSelection`) do not.
            let editing = (window.firstResponder as? NSText)?.isEditable == true
            guard flags.isDisjoint(with: [.command, .option, .control]), !editing,
                  let key = Self.reviewKey(event)
            else { return event }
            let handled = MainActor.assumeIsolated { () -> Bool in
                guard let self, self.navigation.section == .review else { return false }
                // 3a criterion 15: a held key never answers, reveals or starts twice.
                if event.isARepeat { return true }
                return self.reviewFlow.handle(key)
            }
            return handled ? nil : event
        }
    }

    /// ↩, Space, Esc and 1–4 (3a criterion 61).
    private nonisolated static func reviewKey(_ event: NSEvent) -> ReviewFlow.Key? {
        switch event.keyCode {
        case 36, 76: return .returnKey
        case 49: return .space
        case 53: return .escape
        default: break
        }
        switch event.characters {
        case "1": return .answer(.again)
        case "2": return .answer(.hard)
        case "3": return .answer(.good)
        case "4": return .answer(.easy)
        default: return nil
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
                reviews: reviews,
                reviewFlow: reviewFlow,
                writing: writing,
                writingSaver: writingSaver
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
