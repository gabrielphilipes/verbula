import AppKit
import Capabilities
import KeyboardShortcuts

/// P0 · Proposta A · NSMenu padrão (canvas frame `p0-a`, `.doan/canvases/2-panels.html`), phase 1a
/// (criteria 22, 23): "Traduzir…", "Histórico" and "Sair do Verbula" work; 1b adds "Traduzir a seleção"
/// (user decision 2026-12-17, AD-044) and "Capturar da tela"; what later phases
/// deliver is shown disabled (AD-004). 1c: the study-language submenu shows the active pair
/// (AD-056; S3 lists every study language), and before the first-run onboarding is completed the
/// menu is only "Continuar a configuração…" and "Sair do Verbula" (criterion 22).
@MainActor
enum StatusMenu {
    /// Criterion 22: the first-run onboarding is not completed. `target` receives `continueSetup`.
    static func makeSettingUp(target: AnyObject, continueSetup: Selector) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.addItem(item(String(localized: "Continuar a configuração…"), action: continueSetup, target: target))
        menu.addItem(.separator())
        menu.addItem(quitItem())
        return menu
    }

    /// Builds the menu. `target` receives `translate(_:)`, `translateSelection(_:)`, `showHistory(_:)`,
    /// `capture(_:)` and `showSettings(_:)`.
    static func make(
        pair: LanguagePair, target: AnyObject, translate: Selector, translateSelection: Selector,
        history: Selector, capture: Selector, settings: Selector
    ) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false

        // The shortcut recorded in A3, ⌃⌥T by default (AD-005, criterion 27).
        let translateItem = item(String(localized: "Traduzir…"), symbol: "translate", action: translate, target: target)
        translateItem.showCurrentShortcut(for: .openPanel)
        menu.addItem(translateItem)
        // The shortcut recorded in A3, ⌃⌥S by default (AD-014, AD-044).
        let selectionItem = item(
            String(localized: "Traduzir a seleção"), symbol: "text.alignleft", action: translateSelection, target: target
        )
        selectionItem.showCurrentShortcut(for: .translateSelection)
        menu.addItem(selectionItem)
        // The shortcut recorded in A3, ⌃⌥C by default (AD-014, 1b S3).
        let captureItem = item(String(localized: "Capturar da tela"), symbol: "text.viewfinder", action: capture, target: target)
        captureItem.showCurrentShortcut(for: .captureScreen)
        menu.addItem(captureItem)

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

        // Opens the settings window on Atalhos (criterion 29).
        menu.addItem(item(String(localized: "Ajustes…"), key: ",", modifiers: [.command], action: settings, target: target))
        menu.addItem(quitItem())
        return menu
    }

    /// "Sair do Verbula" (⌘Q).
    private static func quitItem() -> NSMenuItem {
        let quit = item(String(localized: "Sair do Verbula"), key: "q", modifiers: [.command],
                        action: #selector(NSApplication.terminate(_:)), target: nil, enabled: true)
        // The canvas draws no icon on this row, but AppKit gives `terminate:` items a system image
        // (`xmark.interface.window`). It is resolved lazily: `image = nil` only sticks once the getter
        // has produced it, so read it first.
        _ = quit.image
        quit.image = nil
        if #available(macOS 27, *) {
            quit.preferredImageVisibility = .hidden
        }
        return quit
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
