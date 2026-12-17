import AppKit
import Capture
import KeyboardShortcuts
import Translate

/// Every gesture that reads the selection or the screen goes through here, and nothing else calls
/// `SelectionReader` or `CaptureFlow` (Must never "Ler sem o seu gesto", AD-020, criterion 8):
/// the global shortcuts, the P0 items, and later the Services provider and the J4-empty buttons.
@MainActor
final class Triggers {
    private let panel: PanelController
    private let gate: PermissionGate
    private let prompts: PermissionPromptController
    private let selection: SelectionReader
    /// Services' source app: the last app active before Verbula (criterion 12).
    private var lastOtherApp = LastOtherApp(ownPID: NSRunningApplication.current.processIdentifier)
    private var servicesProvider: ServicesProvider?

    init(panel: PanelController, gate: PermissionGate, prompts: PermissionPromptController) {
        self.panel = panel
        self.gate = gate
        self.prompts = prompts
        self.selection = SelectionReader(
            accessibility: SystemAccessibilityReader(),
            events: SystemKeyEventPoster(),
            pasteboard: SystemPasteboard(),
            frontmost: SystemFrontmostApp()
        )
    }

    /// Criterion 1: the three global shortcuts through `KeyboardShortcuts` (door 1).
    func registerShortcuts() {
        KeyboardShortcuts.onKeyDown(for: .openPanel) { [weak self] in
            MainActor.assumeIsolated { self?.openPanel() }
        }
        KeyboardShortcuts.onKeyDown(for: .translateSelection) { [weak self] in
            MainActor.assumeIsolated { self?.translateSelection() }
        }
        KeyboardShortcuts.onKeyDown(for: .captureScreen) { [weak self] in
            MainActor.assumeIsolated { self?.captureScreen() }
        }
    }

    /// Services › "Traduzir com Verbula" (door 2, criteria 12-14): the provider of the `NSServices`
    /// entry in `Config/Info.plist`, and the activations that tell which app the text came from.
    func registerServices() {
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let running = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            guard let running else { return }
            let app = SourceApp(pid: running.processIdentifier, name: running.localizedName)
            MainActor.assumeIsolated { self?.lastOtherApp.didActivate(app) }
        }
        let provider = ServicesProvider { [weak self] text in self?.translateFromService(text) }
        servicesProvider = provider
        NSApp.servicesProvider = provider
        NSUpdateDynamicServices()
    }

    /// Criterion 12: P1 with the text, origin `selection`, no Accessibility needed.
    private func translateFromService(_ text: String) {
        let source = RecordSource(origin: .selection, appName: lastOtherApp.app?.name)
        panel.showFromService(text: text, source: source)
    }

    /// ⌃⌥T and P0 "Traduzir…": P1 as in phase 1a.
    func openPanel() {
        panel.show()
    }

    /// ⌃⌥S (criteria 2-6, 9, 11, 38). The app in front is taken at the gesture.
    func translateSelection() {
        let frontmost = NSWorkspace.shared.frontmostApplication
        guard !selection.isReading else { return } // criterion 38

        if case .prompt(let state) = gate.decide(.accessibility) {
            prompts.show(.accessibility, state: state)
            return
        }

        let app = frontmost.flatMap { running -> SourceApp? in
            guard running != NSRunningApplication.current else { return nil }
            return SourceApp(pid: running.processIdentifier, name: running.localizedName)
        }
        Task { [weak self] in
            guard let self else { return }
            switch await self.selection.read(from: app) {
            case .text(let text):
                self.panel.show(text: text, source: RecordSource(origin: .selection, appName: app?.name))
            case .empty:
                self.panel.show()
            case .ignored:
                break
            }
        }
    }

    /// ⌃⌥C: built in S3 (`CaptureFlow`, P3/P4). Registered now so the name and default exist.
    func captureScreen() {}

    /// D3: Verbula wrote to the pasteboard or P1 closed, so a late copy must not be undone any more.
    func pasteboardWrittenOrPanelClosed() {
        selection.stopObserving()
    }
}

/// Receives `translateSelection:userData:error:` from the Services menu (door 2). The text comes on
/// the service pasteboard, so no Accessibility and no ⌘C are involved.
@MainActor
private final class ServicesProvider: NSObject {
    private let onText: (String) -> Void

    init(onText: @escaping (String) -> Void) {
        self.onText = onText
    }

    @objc(translateSelection:userData:error:)
    func translateSelection(
        _ pasteboard: NSPasteboard,
        userData: String?,
        error: AutoreleasingUnsafeMutablePointer<NSString?>
    ) {
        // `.string` is `public.utf8-plain-text`, the entry's only send type.
        onText(pasteboard.string(forType: .string) ?? "")
    }
}
