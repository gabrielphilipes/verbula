import AppKit
import Capabilities

/// P0: the "V" in the menu bar, without a counter (criterion 23), and the menu of `StatusMenu`.
@MainActor
final class StatusItemController: NSObject {
    private let onTranslate: () -> Void
    private let onHistory: () -> Void
    private let onSettings: () -> Void
    private var item: NSStatusItem?

    init(onTranslate: @escaping () -> Void, onHistory: @escaping () -> Void, onSettings: @escaping () -> Void) {
        self.onTranslate = onTranslate
        self.onHistory = onHistory
        self.onSettings = onSettings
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
        StatusMenu.make(
            pair: .phase1a,
            target: self,
            translate: #selector(translate(_:)),
            history: #selector(showHistory(_:)),
            settings: #selector(showSettings(_:))
        )
    }

    @objc private func translate(_ sender: Any?) {
        onTranslate()
    }

    @objc private func showHistory(_ sender: Any?) {
        onHistory()
    }

    @objc private func showSettings(_ sender: Any?) {
        onSettings()
    }

    /// Canvas P0 `.mb-glyph`: serif ("New York"), bold, 14 pt.
    private static var glyphFont: NSFont {
        let base = NSFont.systemFont(ofSize: 14, weight: .bold)
        guard let serif = base.fontDescriptor.withDesign(.serif) else { return base }
        return NSFont(descriptor: serif, size: 14) ?? base
    }
}
