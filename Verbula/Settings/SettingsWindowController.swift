import AppKit
import Capture
import SwiftUI

/// The tabs of the settings toolbar (frames `a2-a`, `a3-a` and `a5-a`). Idiomas (1c), Atalhos and
/// Privacidade exist; the others are shown disabled, without action (AD-013).
enum SettingsTab: String, CaseIterable {
    case general, languages, shortcuts, review, privacy, data, about

    var title: String {
        switch self {
        case .general: String(localized: "Geral")
        case .languages: String(localized: "Idiomas")
        case .shortcuts: String(localized: "Atalhos")
        case .review: String(localized: "Revisão")
        case .privacy: String(localized: "Privacidade")
        case .data: String(localized: "Dados")
        case .about: String(localized: "Sobre")
        }
    }

    var symbol: String {
        switch self {
        case .general: "sun.max"
        case .languages: "globe"
        case .shortcuts: "keyboard"
        case .review: "doc.on.doc"
        case .privacy: "lock"
        case .data: "cylinder"
        case .about: "info.circle"
        }
    }

    var isEnabled: Bool { self == .languages || self == .shortcuts || self == .privacy }

    var identifier: NSToolbarItem.Identifier { .init("settings.\(rawValue)") }
}

/// The settings window (criterion 29): toolbar tabs, the title follows the tab, and it opens on
/// Atalhos (the first enabled tab). Verbula is an accessory app, so showing the window activates it.
@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate, NSToolbarDelegate {
    private let privacy: PrivacySettingsModel
    private let languages: LanguagesSettingsModel
    private var window: NSWindow?
    private var tab: SettingsTab = .shortcuts

    init(gate: PermissionGate, system: SystemPermissions, languages: LanguagesSettingsModel) {
        self.languages = languages
        privacy = PrivacySettingsModel(gate: gate) { permission in
            // As in P5: puts Verbula in the permission's list, then opens its pane (criterion 33).
            system.request(permission)
            system.openSettings(for: permission)
        }
    }

    /// P0 "Ajustes…" and ⌘, : on Atalhos (criterion 29); "Gerenciar idiomas…": on Idiomas (1c
    /// criterion 45).
    func show(tab: SettingsTab = .shortcuts) {
        let window = self.window ?? makeWindow()
        self.window = window
        select(tab)
        NSApp.activate()
        if !window.isVisible { window.center() }
        window.makeKeyAndOrderFront(nil)
    }

    // MARK: Tabs

    private func select(_ tab: SettingsTab) {
        guard tab.isEnabled, let window else { return }
        self.tab = tab
        window.toolbar?.selectedItemIdentifier = tab.identifier
        window.title = tab.title
        let content: AnyView = switch tab {
        case .privacy: AnyView(PrivacySettingsView(model: privacy))
        case .languages: AnyView(LanguagesSettingsView(model: languages))
        default: AnyView(ShortcutsSettingsView())
        }
        let hosting = NSHostingView(rootView: content)
        hosting.sceneBridgingOptions = []
        let size = hosting.fittingSize
        // Keep the top edge where it is while the height follows the tab.
        let oldFrame = window.frame
        window.contentView = hosting
        let frame = window.frameRect(forContentRect: NSRect(origin: .zero, size: size))
        window.setFrame(
            NSRect(x: oldFrame.minX, y: oldFrame.maxY - frame.height, width: frame.width, height: frame.height),
            display: true,
            animate: window.isVisible
        )
        if tab == .privacy { privacy.refresh() }
        if tab == .languages { languages.refresh() }
    }

    @objc private func selectTab(_ sender: NSToolbarItem) {
        guard let tab = SettingsTab.allCases.first(where: { $0.identifier == sender.itemIdentifier }) else { return }
        select(tab)
    }

    // MARK: NSWindowDelegate

    /// Criterion 33: the permission state is read again whenever the window becomes key again,
    /// e.g. coming back from System Settings.
    func windowDidBecomeKey(_ notification: Notification) {
        privacy.refresh()
        // Models downloaded in System Settings › Idioma e Região (1c criterion 44).
        if tab == .languages { languages.refresh() }
    }

    // MARK: NSToolbarDelegate

    func toolbar(
        _ toolbar: NSToolbar,
        itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier,
        willBeInsertedIntoToolbar flag: Bool
    ) -> NSToolbarItem? {
        guard let tab = SettingsTab.allCases.first(where: { $0.identifier == itemIdentifier }) else { return nil }
        let item = NSToolbarItem(itemIdentifier: itemIdentifier)
        item.label = tab.title
        item.image = NSImage(systemSymbolName: tab.symbol, accessibilityDescription: nil)
        item.autovalidates = false
        if tab.isEnabled {
            item.target = self
            item.action = #selector(selectTab(_:))
        } else {
            item.isEnabled = false
            item.toolTip = String(localized: "Disponível em uma próxima versão")
        }
        return item
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        SettingsTab.allCases.map(\.identifier)
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        SettingsTab.allCases.map(\.identifier)
    }

    func toolbarSelectableItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        SettingsTab.allCases.filter(\.isEnabled).map(\.identifier)
    }

    // MARK: Window

    private func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: SettingsForm.width, height: 300),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: true
        )
        let toolbar = NSToolbar(identifier: "VerbulaSettingsToolbar")
        toolbar.delegate = self
        toolbar.displayMode = .iconAndLabel
        toolbar.allowsUserCustomization = false
        window.toolbar = toolbar
        window.toolbarStyle = .preference
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.delegate = self
        return window
    }
}
