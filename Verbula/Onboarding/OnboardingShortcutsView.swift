import Capture
import KeyboardShortcuts
import SwiftUI

/// O4 · Atalhos (frame `o4-a`, criteria 19-21): the three global shortcuts in the
/// `KeyboardShortcuts.Recorder` of A3 (same validation and alerts, AD-017, AD-048) and "Experimente
/// agora", filled by `OnboardingShortcutRule` through `Triggers.intercept` (AD-051).
struct OnboardingShortcutsView: View {
    let model: OnboardingModel

    var body: some View {
        VStack(spacing: 0) {
            Image(systemName: "keyboard")
                .font(.system(size: 24))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            OnboardingTitle(String(localized: "Atalhos"))
                .padding(.top, 14)
                .padding(.bottom, 6)
            OnboardingSubtitle(String(localized: "Use o Verbula sobre qualquer app. Clique em um atalho para trocá-lo."))
                .padding(.bottom, 18)
            SettingsBox {
                ForEach(Array(ShortcutAction.allCases.enumerated()), id: \.element) { index, action in
                    if index > 0 { SettingsRowDivider() }
                    row(action)
                }
            }
            .frame(width: 400)
            tryIt
                .padding(.top, 14)
        }
    }

    private func row(_ action: ShortcutAction) -> some View {
        HStack(spacing: 12) {
            Text(action.title)
                .font(.system(size: 13))
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityHidden(true)
            KeyboardShortcuts.Recorder(for: action.name)
                .shortcutValidation { action.validate($0) }
                .frame(width: 136)
                .accessibilityLabel(action.title)
        }
        .settingsRowPadding()
    }

    /// `.tryit`: 400 pt, a 1 pt separator outline, the prompt and the last shortcut that worked.
    private var tryIt: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(String(localized: "Experimente agora: pressione um atalho"))
                .foregroundStyle(.tertiary)
            if let action = model.triedShortcut {
                Label(confirmation(action), systemImage: "checkmark.circle")
                    .labelStyle(TryItLabelStyle())
                    .foregroundStyle(.green)
                    .fontWeight(.medium)
            }
        }
        .font(.system(size: 12))
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .frame(width: 400, alignment: .leading)
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color(nsColor: .separatorColor)))
        .accessibilityElement(children: .combine)
    }

    /// Criteria 20, 21 (Q3): "<atalho> funcionou: …" with the current shortcut ("⌃⌥ T").
    private func confirmation(_ action: ShortcutAction) -> String {
        let keys = KeyboardShortcuts.getShortcut(for: action.name).map(Self.keys) ?? ""
        return switch action {
        case .openPanel: String(localized: "\(keys) funcionou: o painel abriu")
        case .translateSelection: String(localized: "\(keys) funcionou: traduz o texto selecionado")
        case .captureScreen: String(localized: "\(keys) funcionou: captura uma área da tela")
        }
    }

    /// "⌃⌥T" → "⌃⌥ T": the modifiers, a space and the key, as the canvas writes shortcuts.
    static func keys(_ shortcut: KeyboardShortcuts.Shortcut) -> String {
        let text = shortcut.description
        let modifiers = text.prefix { "⌃⌥⇧⌘🌐".contains($0) }
        guard !modifiers.isEmpty, modifiers.count < text.count else { return text }
        return "\(modifiers) \(text.dropFirst(modifiers.count))"
    }
}

/// `.ok-line`: the 14 pt check 6 pt before the text.
private struct TryItLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon.font(.system(size: 13))
            configuration.title
        }
    }
}
