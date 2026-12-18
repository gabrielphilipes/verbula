import AppKit
import Capabilities
import KeyboardShortcuts

/// P0: the "V" in the menu bar, without a counter (criterion 23), and the menu of `StatusMenu`.
@MainActor
final class StatusItemController: NSObject {
    private let onTranslate: () -> Void
    private let onTranslateSelection: () -> Void
    private let onHistory: () -> Void
    private let onCapture: () -> Void
    private let onSettings: () -> Void
    private var item: NSStatusItem?
    private var captureItem: NSMenuItem?

    init(
        onTranslate: @escaping () -> Void,
        onTranslateSelection: @escaping () -> Void,
        onHistory: @escaping () -> Void,
        onCapture: @escaping () -> Void,
        onSettings: @escaping () -> Void
    ) {
        self.onTranslate = onTranslate
        self.onTranslateSelection = onTranslateSelection
        self.onHistory = onHistory
        self.onCapture = onCapture
        self.onSettings = onSettings
    }

    /// Criterion 27 (F3.5): "Capturar da tela" disappears when the OCR reads no language of the pair.
    func setCaptureAvailable(_ available: Bool) {
        captureItem?.isHidden = !available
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
        let menu = StatusMenu.make(
            pair: .phase1a,
            target: self,
            translate: #selector(translate(_:)),
            translateSelection: #selector(translateSelection(_:)),
            history: #selector(showHistory(_:)),
            capture: #selector(capture(_:)),
            settings: #selector(showSettings(_:))
        )
        // `StatusMenu` already shows the current shortcut (criterion 27); kept to hide it (F3.5).
        captureItem = menu.items.first { $0.action == #selector(capture(_:)) }
        return menu
    }

    @objc private func capture(_ sender: Any?) {
        onCapture()
    }

    @objc private func translate(_ sender: Any?) {
        onTranslate()
    }

    @objc private func translateSelection(_ sender: Any?) {
        onTranslateSelection()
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
