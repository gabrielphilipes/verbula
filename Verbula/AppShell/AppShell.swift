import AppKit
import Capabilities
import Capture
import os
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

    init() {
        let provider = AppleTranslationProvider()
        let controller = TranslationController(
            pair: .phase1a,
            provider: provider,
            detector: DirectionDetector()
        )
        let panel = PanelController(controller: controller, provider: provider)
        let historyURL = HistoryStoreLocation.storeURL(
            home: FileManager.default.homeDirectoryForCurrentUser,
            bundleIdentifier: Bundle.main.bundleIdentifier
        )
        let history = HistoryStore(container: Self.makeHistoryContainer(url: historyURL))
        let recorder = HistoryRecorder(controller: controller, store: history)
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
        let settings = SettingsWindowController(gate: gate, system: SystemPermissions())
        let mainWindow = MainWindowController(
            store: history,
            storeFolder: historyURL.deletingLastPathComponent(),
            pair: .phase1a,
            emptyActions: HistoryEmptyActions(
                translate: { triggers.openPanel() },
                translateSelection: { triggers.translateSelectionOfPreviousApp() },
                captureScreen: { triggers.captureScreen() },
                capture: triggers.captureAvailability
            )
        )
        self.provider = provider
        self.controller = controller
        self.panel = panel
        self.history = history
        self.historyRecorder = recorder
        self.mainWindow = mainWindow
        self.settings = settings
        self.triggers = triggers
        self.statusItem = StatusItemController(
            onTranslate: { triggers.openPanel() },
            onTranslateSelection: { triggers.translateSelectionFromMenu() },
            onHistory: { mainWindow.showHistory() },
            onCapture: { triggers.captureScreen() },
            onSettings: { settings.show() }
        )
        let statusItem = self.statusItem
        triggers.captureAvailability.onChange = { statusItem.setCaptureAvailable($0) }
    }

    /// P0 "Ajustes…" and ⌘, (criterion 29).
    func showSettings() {
        settings.show()
    }

    func start() {
        statusItem.install()
        triggers.registerShortcuts()
        triggers.prepareCapture()
        triggers.registerServices()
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
