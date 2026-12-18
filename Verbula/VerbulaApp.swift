import SwiftUI

/// Entry point. The app lives in the menu bar (`LSUIElement = YES`); AppKit owns the status item,
/// the global shortcut and the P1 panel through `AppDelegate`.
@main
struct VerbulaApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // No window at launch. The main window (J4) is an AppKit window opened from P0.
        Settings { EmptyView() }
            .commands {
                // ⌘, opens Verbula's own settings window on Geral (1c criterion 50), not the empty
                // SwiftUI scene.
                CommandGroup(replacing: .appSettings) {
                    Button(String(localized: "Ajustes…")) { appDelegate.showSettings() }
                        .keyboardShortcut(",", modifiers: .command)
                }
            }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var shell: AppShell?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let shell = AppShell()
        shell.start()
        self.shell = shell
        // Criterion 39: the macOS session is ending (log out, restart, shut down).
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willPowerOffNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.recordHistory() }
        }
    }

    /// Criterion 39: "Sair do Verbula" (⌘Q) or the session ending with a translation on screen.
    func applicationWillTerminate(_ notification: Notification) {
        recordHistory()
    }

    func showSettings() {
        shell?.showSettings()
    }

    private func recordHistory() {
        shell?.historyRecorder.recordCurrent()
    }
}
