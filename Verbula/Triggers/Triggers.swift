import AppKit
import Capabilities
import Capture
import KeyboardShortcuts
import Observation
import os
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
    private let capture: CaptureFlow
    private let recognizer = TextRecognizer()
    /// The active pair (AD-056); `nil` until the onboarding chooses one. Set by `updateCapture(for:)`.
    private var pair: LanguagePair?
    /// Asked first by every global shortcut and by Services, with the shortcut (`nil` for Services).
    /// Returns `true` when the gesture was taken (criterion 22: while the first-run onboarding is
    /// open it only brings the onboarding forward; S2 adds the O4 rule). P0 items are not asked: the
    /// first-run P0 has no such items.
    var intercept: ((ShortcutAction?) -> Bool)?
    /// Whether the ⌃⌥C handler was registered (once, at the first pair the OCR reads); later pairs
    /// enable or disable it (1c criterion 35).
    private var captureHandlerRegistered = false
    /// Whether the OCR reads a language of the pair; P0 and J4 hide "Capturar da tela" without it.
    let captureAvailability = CaptureAvailability()
    /// The last app active before Verbula, for the J4-empty "Traduzir a seleção" (Q21).
    private var activations = ActivationHistory(ownPID: ProcessInfo.processInfo.processIdentifier)
    private var activationObservers: [NSObjectProtocol] = []
    private var servicesProvider: ServicesProvider?

    private static let logger = Logger(subsystem: "io.github.gabrielphilipes.verbula", category: "capture")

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
        self.capture = CaptureFlow(pasteboard: SystemCapturePasteboard())
        observeActivations()
    }

    /// Criterion 1: the three global shortcuts through `KeyboardShortcuts` (door 1).
    func registerShortcuts() {
        KeyboardShortcuts.onKeyDown(for: .openPanel) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.intercept?(.openPanel) != true else { return }
                self.openPanel()
            }
        }
        KeyboardShortcuts.onKeyDown(for: .translateSelection) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.intercept?(.translateSelection) != true else { return }
                self.translateSelection()
            }
        }
        // ⌃⌥C only once the OCR is known to read the pair (criterion 27, F3.5): see `updateCapture(for:)`.
    }

    /// App start (criteria 21, 24): deletes leftover capture files in the background. Never delays
    /// the launch or the first ⌃⌥T.
    func prepareCapture() {
        let capture = capture
        Task.detached(priority: .utility) { capture.sweep() }
    }

    /// The active pair is known or changed: decides in the background whether the OCR reads a
    /// language of the pair (criterion 27), registers ⌃⌥C the first time it does and warms the OCR
    /// up. 1c criterion 35: a pair the OCR does not read hides "Capturar da tela" (P0, J4) and
    /// unregisters ⌃⌥C, so the combination reaches the app in front; a pair it reads brings both back.
    func updateCapture(for pair: LanguagePair) {
        guard pair != self.pair else { return }
        self.pair = pair
        let recognizer = recognizer
        Task { [weak self] in
            let supported = await Task.detached(priority: .utility) { recognizer.supportsCapture(for: pair) }.value
            guard let self, self.pair == pair else { return }
            self.captureAvailability.set(supported)
            guard supported else {
                KeyboardShortcuts.disable(.captureScreen)
                return
            }
            KeyboardShortcuts.enable(.captureScreen)
            if !self.captureHandlerRegistered {
                self.captureHandlerRegistered = true
                KeyboardShortcuts.onKeyDown(for: .captureScreen) { [weak self] in
                    MainActor.assumeIsolated {
                        guard let self, self.intercept?(.captureScreen) != true else { return }
                        self.captureScreen()
                    }
                }
            }
            recognizer.warmUp(pair: pair)
        }
    }

    /// Services › "Traduzir com Verbula" (door 2, criteria 12-14): the provider of the `NSServices`
    /// entry in `Config/Info.plist`, and the activations that tell which app the text came from.
    func registerServices() {
        let provider = ServicesProvider { [weak self] text in
            guard let self, self.intercept?(nil) != true else { return }
            self.translateFromService(text)
        }
        servicesProvider = provider
        NSApp.servicesProvider = provider
        NSUpdateDynamicServices()
    }

    /// Criterion 12: P1 with the text, origin `selection`, no Accessibility needed.
    private func translateFromService(_ text: String) {
        let previous = activations.previousApp { pid in
            NSRunningApplication(processIdentifier: pid).map { !$0.isTerminated } ?? false
        }
        let source = RecordSource(origin: .selection, appName: previous?.name)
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

    /// ⌃⌥C, P0 "Capturar da tela", J4 "Capturar da tela" and P4 "Capturar de novo" (criteria 15-18,
    /// 22, 25, 36). The app in front is taken at the gesture: its name goes to the history.
    func captureScreen() {
        guard captureAvailability.isAvailable else { return }
        if case .prompt(let state) = gate.decide(.screenRecording) {
            prompts.show(.screenRecording, state: state)
            return
        }
        let frontmost = NSWorkspace.shared.frontmostApplication
        let appName = frontmost == NSRunningApplication.current ? nil : frontmost?.localizedName
        let source = RecordSource(origin: .capture, appName: appName)
        // Criterion 15: P1/P4 hides, after recording its completed translation.
        panel.close()
        Task { [weak self] in
            guard let self else { return }
            switch await self.capture.capture() {
            case .captured(let image, _):
                self.panel.showCapture(image, source: source)
            case .cancelled, .alreadyCapturing:
                // Criterion 16: Esc shows nothing; the app in front keeps the focus.
                break
            case .failed(let error):
                Self.logger.error("capture failed: \(String(describing: error), privacy: .public)")
                self.panel.showCapture(nil, source: source)
            }
        }
    }

    /// P0 "Traduzir a seleção" (AD-044). A status menu does not activate Verbula, so the app in front
    /// is still the one with the selection; when Verbula itself is in front (its main window), the
    /// last app before it is used, as in J4.
    func translateSelectionFromMenu() {
        if NSWorkspace.shared.frontmostApplication == NSRunningApplication.current {
            translateSelectionOfPreviousApp()
        } else {
            translateSelection()
        }
    }

    /// J4-empty "Traduzir a seleção" (criterion 28, Q21): reactivates the last app active before
    /// Verbula and reads its selection as ⌃⌥S does; with no previous app, an empty P1.
    func translateSelectionOfPreviousApp() {
        if case .prompt(let state) = gate.decide(.accessibility) {
            prompts.show(.accessibility, state: state)
            return
        }
        let previous = activations.previousApp { pid in
            NSRunningApplication(processIdentifier: pid).map { !$0.isTerminated } ?? false
        }
        guard let previous, let app = NSRunningApplication(processIdentifier: previous.pid) else {
            panel.show()
            return
        }
        app.activate(from: .current, options: [])
        Task { [weak self] in
            // Waits up to 1 s for the app to be in front, so ⌃⌥S takes it and not Verbula.
            for _ in 0..<50 where NSWorkspace.shared.frontmostApplication?.processIdentifier != previous.pid {
                try? await Task.sleep(for: .milliseconds(20))
            }
            self?.translateSelection()
        }
    }

    private func observeActivations() {
        // No seed at launch: when Services opens Verbula, no app before it is known (criterion 12).
        let center = NSWorkspace.shared.notificationCenter
        activationObservers.append(center.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            let source = SourceApp(pid: app.processIdentifier, name: app.localizedName)
            MainActor.assumeIsolated { self?.activations.activated(source) }
        })
        activationObservers.append(center.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            let pid = app.processIdentifier
            MainActor.assumeIsolated { self?.activations.terminated(pid: pid) }
        })
    }

    /// D3: Verbula wrote to the pasteboard or P1 closed, so a late copy must not be undone any more.
    func pasteboardWrittenOrPanelClosed() {
        selection.stopObserving()
    }
}

/// Whether "Capturar da tela" exists on this Mac: the OCR reads a language of the pair (criterion 27,
/// F3.5). P0 and the J4 empty state read it; it is decided once, in the background, at launch.
@MainActor @Observable
final class CaptureAvailability {
    fileprivate(set) var isAvailable = true
    /// Called when `isAvailable` changes (P0 is AppKit and does not observe).
    @ObservationIgnored var onChange: ((Bool) -> Void)?

    fileprivate func set(_ value: Bool) {
        isAvailable = value
        onChange?(value)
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
