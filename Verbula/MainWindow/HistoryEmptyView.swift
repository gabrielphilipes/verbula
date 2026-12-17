import SwiftUI

/// J4 · Histórico vazio (canvas frame `j4-vazio`, criterion 29). Shortcuts from AD-005; "Traduzir
/// a seleção" and "Capturar da tela" (with the "⌃⌥C" key cap the frame draws) are disabled until
/// phase 1b (AD-004). The canvas note
/// "Atalhos ilustrativos…" is a design note, not product copy.
struct HistoryEmptyView: View {
    let onTranslate: () -> Void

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
                Button(String(localized: "Traduzir…"), action: onTranslate)
                Keycap("⌃⌥T")
            }
            .padding(.bottom, 12)

            HStack(spacing: 20) {
                HStack(spacing: 6) {
                    Label(String(localized: "Traduzir a seleção"), systemImage: "text.alignleft")
                    Keycap("⌃⌥S")
                }
                HStack(spacing: 6) {
                    Label(String(localized: "Capturar da tela"), systemImage: "camera")
                    Keycap("⌃⌥C")
                }
            }
            .foregroundStyle(.secondary)
            .disabled(true)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isStaticText)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .textBackgroundColor))
    }
}

/// A shortcut drawn as a key cap ("⌃⌥T").
private struct Keycap: View {
    let keys: String

    init(_ keys: String) { self.keys = keys }

    var body: some View {
        Text(verbatim: keys)
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 4))
    }
}
