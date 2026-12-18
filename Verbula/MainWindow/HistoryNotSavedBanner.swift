import AppKit
import SwiftUI

/// J4 · Aprovada · Histórico não está sendo salvo (canvas frame `j4-nao-salvo`, issue #5):
/// pending action shown below the toolbar, above the list and the detail (or the empty state),
/// while the history lives only in memory because the store on disk could not be opened.
struct HistoryNotSavedBanner: View {
    /// Folder of the store (`Application Support/Verbula` or `Verbula Dev`).
    let storeFolder: URL

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 14))
                    .foregroundStyle(.orange)
                    .accessibilityHidden(true)
                Text("O histórico não está sendo salvo: não foi possível abrir o arquivo do histórico no disco. As traduções desta sessão somem ao sair do Verbula.")
                    .font(.system(size: 12.5))
                    .lineSpacing(3.1)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button(String(localized: "Mostrar no Finder"), action: reveal)
            }
            .padding(EdgeInsets(top: 8, leading: 14, bottom: 8, trailing: 14))
            .background(Color.orangeTint)
            Divider()
        }
        .accessibilityElement(children: .contain)
    }

    /// Selects the store folder in the Finder; when it was never created, opens its parent.
    private func reveal() {
        if FileManager.default.fileExists(atPath: storeFolder.path(percentEncoded: false)) {
            NSWorkspace.shared.activateFileViewerSelecting([storeFolder])
        } else {
            NSWorkspace.shared.open(storeFolder.deletingLastPathComponent())
        }
    }
}
