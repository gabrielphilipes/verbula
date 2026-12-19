import KeyboardShortcuts
import SwiftUI

/// What the J4 empty-state buttons do: each the same as its shortcut, through `Triggers` (AD-020).
struct HistoryEmptyActions {
    let translate: () -> Void
    /// Q21: reactivates the last app before Verbula and reads its selection.
    let translateSelection: () -> Void
    let captureScreen: () -> Void
    /// "Capturar da tela" is hidden when the OCR reads no language of the pair (F3.5).
    let capture: CaptureAvailability
}

/// J4 · Histórico vazio (canvas frame `j4-vazio`, 1b criterion 28): "Traduzir…", "Traduzir a seleção"
/// and "Capturar da tela" work, each with its current shortcut (none when the author cleared it).
/// The canvas note "Atalhos ilustrativos…" is a design note, not product copy.
struct HistoryEmptyView: View {
    let actions: HistoryEmptyActions

    var body: some View {
        VStack(spacing: 0) {
            Image(systemName: "clock")
                .font(.system(size: 30, weight: .regular))
                .foregroundStyle(.secondary)
                .padding(.bottom, 12)
            Text("Nenhuma tradução ainda")
                .font(.title2.weight(.semibold))
                .padding(.bottom, 8)
            Text("Tudo o que você traduzir, digitado, selecionado ou capturado da tela, fica guardado aqui para consultar depois.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                // Two lines, as in the capture (SF Pro sets wider here than in the canvas's 360 px).
                .frame(maxWidth: 400)
                .padding(.bottom, 20)

            HStack(spacing: 8) {
                Button(String(localized: "Traduzir…"), action: actions.translate)
                Keycap(for: .openPanel)
            }
            .padding(.bottom, 12)

            HStack(spacing: 20) {
                HStack(spacing: 6) {
                    Button(action: actions.translateSelection) {
                        Label(String(localized: "Traduzir a seleção"), systemImage: "text.alignleft")
                    }
                    .buttonStyle(.plain)
                    Keycap(for: .translateSelection)
                }
                if actions.capture.isAvailable {
                    HStack(spacing: 6) {
                        Button(action: actions.captureScreen) {
                            Label(String(localized: "Capturar da tela"), systemImage: "camera")
                        }
                        .buttonStyle(.plain)
                        Keycap(for: .captureScreen)
                    }
                }
            }
            .foregroundStyle(Color.primary.opacity(0.72))
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .textBackgroundColor))
    }
}

/// A shortcut drawn as a key cap ("⌃⌥T"): the current shortcut of `name`, read from
/// `KeyboardShortcuts`; nothing when the author cleared it. Also used by the J2 empty state.
struct Keycap: View {
    let name: KeyboardShortcuts.Name

    init(for name: KeyboardShortcuts.Name) { self.name = name }

    var body: some View {
        if let shortcut = KeyboardShortcuts.getShortcut(for: name) {
            cap(shortcut.description)
                .accessibilityLabel(Text("Atalho \(shortcut.description)"))
        }
    }

    private func cap(_ keys: String) -> some View {
        Text(verbatim: keys)
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 4))
    }
}
