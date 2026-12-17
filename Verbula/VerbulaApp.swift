import SwiftUI

/// Entry point. The app lives in the menu bar (`LSUIElement = YES`); AppKit owns the status item,
/// the global shortcut and the P1 panel through `AppDelegate`.
@main
struct VerbulaApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // No window at launch. The main window (J4) arrives in S3.
        Settings { EmptyView() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var shell: AppShell?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let shell = AppShell()
        shell.start()
        self.shell = shell
    }
}
