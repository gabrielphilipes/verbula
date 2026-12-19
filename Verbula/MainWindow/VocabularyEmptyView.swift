import SwiftUI

/// J2 · Vocabulário vazio (canvas frame `j2-b-vazio`, 2b criterion 3): "Traduzir…" does the same as
/// the J4 empty state's, with the current A3 shortcut beside it (none when it was cleared).
struct VocabularyEmptyView: View {
    let translate: () -> Void

    var body: some View {
        // `.empty` of the canvas: 8 pt between the lines.
        VStack(spacing: 8) {
            Image(systemName: "book")
                .font(.system(size: 30, weight: .regular))
                .foregroundStyle(.secondary)
                .padding(.bottom, 4)
                .accessibilityHidden(true)
            Text("Nenhuma palavra salva ainda")
                .font(.system(size: 17, weight: .semibold))
            Text("Clique em uma palavra traduzida e salve-a para vê-la aqui.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 400)
            HStack(spacing: 8) {
                Button(String(localized: "Traduzir…"), action: translate)
                Keycap(for: .openPanel)
            }
            .padding(.top, 4)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .textBackgroundColor))
    }
}
