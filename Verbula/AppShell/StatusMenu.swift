import AppKit
import Capabilities

/// P0 · Proposta A · NSMenu padrão (canvas frame `p0-a`, `.doan/canvases/2-panels.html`), phase 1a
/// (criteria 22, 23): "Traduzir…", "Histórico" and "Sair do Verbula" work; what later phases
/// deliver is shown disabled (AD-004); the study-language submenu lists only English (AD-010).
@MainActor
enum StatusMenu {
    /// Builds the menu. `target` receives `translate(_:)`, `showHistory(_:)` and `capture`.
    static func make(pair: LanguagePair, target: AnyObject, translate: Selector, history: Selector, capture: Selector) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false

        // ⌃⌥T (AD-005).
        menu.addItem(item(String(localized: "Traduzir…"), symbol: "translate", key: "t", modifiers: [.control, .option],
                          action: translate, target: target))
        // ⌃⌥C (AD-014, 1b S3).
        menu.addItem(item(String(localized: "Capturar da tela"), symbol: "text.viewfinder", key: "c", modifiers: [.control, .option],
                          action: capture, target: target))

        menu.addItem(.separator())

        // "Revisar" without the card counter (phase 3).
        menu.addItem(item(String(localized: "Revisar"), symbol: "square.on.square", key: "r", modifiers: [.command]))
        menu.addItem(item(String(localized: "Vocabulário"), symbol: "book", key: "2", modifiers: [.command]))
        menu.addItem(item(String(localized: "Escrever"), symbol: "pencil", key: "3", modifiers: [.command]))
        menu.addItem(item(String(localized: "Histórico"), symbol: "clock", key: "y", modifiers: [.command],
                          action: history, target: target))

        menu.addItem(.separator())

        let studyName = LanguageNames.capitalized(pair.study)
        let language = item(String(localized: "Idioma de estudo: \(studyName)"), symbol: "globe", enabled: true)
        let submenu = NSMenu()
        submenu.autoenablesItems = false
        let study = NSMenuItem(title: studyName, action: nil, keyEquivalent: "")
        study.state = .on
        study.isEnabled = true
        submenu.addItem(study)
        submenu.addItem(.separator())
        submenu.addItem(item(String(localized: "Gerenciar idiomas…")))
        language.submenu = submenu
        menu.addItem(language)

        menu.addItem(.separator())

        menu.addItem(item(String(localized: "Ajustes…"), key: ",", modifiers: [.command]))
        let quit = item(String(localized: "Sair do Verbula"), key: "q", modifiers: [.command],
                        action: #selector(NSApplication.terminate(_:)), target: nil, enabled: true)
        menu.addItem(quit)
        // The canvas draws no icon on this row, but AppKit gives `terminate:` items a system image
        // (`xmark.interface.window`). It is resolved lazily: `image = nil` only sticks once the getter
        // has produced it, so read it first.
        _ = quit.image
        quit.image = nil
        if #available(macOS 27, *) {
            quit.preferredImageVisibility = .hidden
        }
        return menu
    }

    /// A menu item; disabled unless it has an action (or `enabled` says otherwise).
    private static func item(
        _ title: String,
        symbol: String? = nil,
        key: String = "",
        modifiers: NSEvent.ModifierFlags = [],
        action: Selector? = nil,
        target: AnyObject? = nil,
        enabled: Bool? = nil
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        item.target = target
        if let symbol {
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            // macOS 27 hides menu item images by default; the canvas draws these icons.
            if #available(macOS 27, *) {
                item.preferredImageVisibility = .visible
            }
        }
        item.isEnabled = enabled ?? (action != nil)
        return item
    }
}
