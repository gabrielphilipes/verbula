import Capture
import KeyboardShortcuts
import SwiftUI

/// A3 · Atalhos (canvas frame `a3-a`, `.doan/canvases/4-settings.html`; criteria 30-32, 34).
/// Each row is a `KeyboardShortcuts.Recorder`: a recording takes effect at once, × clears it.
/// A combination taken by the system gets the package's own alert (AD-017); one already used by
/// another Verbula action is refused with the Q22 text.
struct ShortcutsSettingsView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: SettingsForm.blockSpacing) {
            SettingsSection(
                String(localized: "Atalhos globais"),
                footer: String(localized: "Clique em um campo e pressione a nova combinação.")
            ) {
                ForEach(Array(ShortcutAction.allCases.enumerated()), id: \.element) { index, action in
                    if index > 0 { SettingsRowDivider() }
                    ShortcutRow(action: action)
                }
            }
        }
        .padding(SettingsForm.padding)
        .frame(width: SettingsForm.width, alignment: .topLeading)
    }
}

private struct ShortcutRow: View {
    let action: ShortcutAction

    var body: some View {
        HStack(spacing: 12) {
            SettingsRowLabel(title: action.title, description: action.detail)
                .accessibilityHidden(true)
            KeyboardShortcuts.Recorder(for: action.name)
                .shortcutValidation { shortcut in
                    Self.validate(shortcut, for: action)
                }
                .frame(width: 136)
                .accessibilityLabel(action.title)
                .accessibilityHint(action.detail)
        }
        .settingsRowPadding()
    }

    /// Q22: "Este atalho já é usado pelo Verbula em “<nome da ação>”. Escolha outro."
    private static func validate(
        _ shortcut: KeyboardShortcuts.Shortcut,
        for action: ShortcutAction
    ) -> KeyboardShortcuts.ValidationResult {
        let candidate = ShortcutKeys(carbonKeyCode: shortcut.carbonKeyCode, carbonModifiers: shortcut.carbonModifiers)
        let owner = ShortcutConflicts.otherAction(using: candidate, recordingFor: action) { other in
            KeyboardShortcuts.getShortcut(for: other.name).map {
                ShortcutKeys(carbonKeyCode: $0.carbonKeyCode, carbonModifiers: $0.carbonModifiers)
            }
        }
        guard let owner else { return .allow }
        return .disallow(reason: String(localized: "Este atalho já é usado pelo Verbula em “\(owner.title)”. Escolha outro."))
    }
}

extension ShortcutAction {
    /// The `KeyboardShortcuts` name of the action (`Triggers/ShortcutNames.swift`).
    var name: KeyboardShortcuts.Name {
        switch self {
        case .openPanel: .openPanel
        case .translateSelection: .translateSelection
        case .captureScreen: .captureScreen
        }
    }

    /// The A3 row title; also the "<nome da ação>" of the Q22 alert.
    var title: String {
        switch self {
        case .openPanel: String(localized: "Abrir o painel de tradução")
        case .translateSelection: String(localized: "Traduzir a seleção")
        case .captureScreen: String(localized: "Capturar da tela")
        }
    }

    var detail: String {
        switch self {
        case .openPanel: String(localized: "Abre o painel com o campo em foco")
        case .translateSelection: String(localized: "Lê o texto selecionado em qualquer app (pede Acessibilidade)")
        case .captureScreen: String(localized: "Marca uma área e traduz o texto reconhecido")
        }
    }
}
