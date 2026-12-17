import AppKit

/// P0 in S1: the "V" in the menu bar with "Traduzir…" (⌃⌥T) and "Sair do Verbula" (⌘Q).
/// The full P0 menu arrives in S3.
@MainActor
final class StatusItemController: NSObject {
    private let onTranslate: () -> Void
    private var item: NSStatusItem?

    init(onTranslate: @escaping () -> Void) {
        self.onTranslate = onTranslate
    }

    func install() {
        guard item == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.attributedTitle = NSAttributedString(string: "V", attributes: [.font: Self.glyphFont])
            button.setAccessibilityLabel("Verbula")
        }
        item.menu = makeMenu()
        self.item = item
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false

        let translate = NSMenuItem(
            title: String(localized: "Traduzir…"),
            action: #selector(translate(_:)),
            keyEquivalent: "t"
        )
        translate.keyEquivalentModifierMask = [.control, .option]
        translate.target = self
        menu.addItem(translate)

        menu.addItem(.separator())

        let quit = NSMenuItem(
            title: String(localized: "Sair do Verbula"),
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        quit.keyEquivalentModifierMask = [.command]
        menu.addItem(quit)
        return menu
    }

    @objc private func translate(_ sender: Any?) {
        onTranslate()
    }

    /// Canvas P0 `.mb-glyph`: serif ("New York"), bold, 14 pt.
    private static var glyphFont: NSFont {
        let base = NSFont.systemFont(ofSize: 14, weight: .bold)
        guard let serif = base.fontDescriptor.withDesign(.serif) else { return base }
        return NSFont(descriptor: serif, size: 14) ?? base
    }
}
