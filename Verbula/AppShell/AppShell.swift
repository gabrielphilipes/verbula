import AppKit
import Capabilities
import Translate

/// Door 1: wires the menu bar item, the global shortcut and the P1 panel to the `VerbulaKit` rules.
/// Owns the single translation provider and controller of the app.
@MainActor
final class AppShell {
    private let provider: AppleTranslationProvider
    private let controller: TranslationController
    private let panel: PanelController
    private let statusItem: StatusItemController
    private let hotKey = GlobalHotKey()

    init() {
        let provider = AppleTranslationProvider()
        let controller = TranslationController(
            pair: .phase1a,
            provider: provider,
            detector: DirectionDetector()
        )
        let panel = PanelController(controller: controller, provider: provider)
        self.provider = provider
        self.controller = controller
        self.panel = panel
        self.statusItem = StatusItemController(onTranslate: { panel.show() })
    }

    func start() {
        statusItem.install()
        let panel = self.panel
        // Fails silently (logged) when another app owns ⌃⌥T; "Traduzir…" keeps working.
        hotKey.register { panel.show() }
    }

}
