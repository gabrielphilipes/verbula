import Study
import SwiftUI

/// A6 · Dados (canvas frames `a6-a`, `a6-c`, `.doan/canvases/4-settings.html`; phase 3b, F6.4).
struct DataSettingsView: View {
    let model: DataSettingsModel

    var body: some View {
        let hasWords = model.activeWordCount > 0
        VStack(alignment: .leading, spacing: SettingsForm.blockSpacing) {
            SettingsSection(String(localized: "Exportar vocabulário")) {
                DataRow(
                    title: String(localized: "Anki"),
                    description: String(localized: "Arquivo de texto com tabulações, importável no Anki"),
                    button: String(localized: "Exportar…"),
                    accessibilityLabel: String(localized: "Exportar para o Anki"),
                    isEnabled: hasWords && !model.isBusy,
                    failure: model.failed == .anki ? DataSettingsView.exportFailure : nil,
                    action: model.exportAnki
                )
                SettingsRowDivider()
                DataRow(
                    title: String(localized: "CSV"),
                    description: String(localized: "Palavras do idioma de estudo ativo"),
                    button: String(localized: "Exportar…"),
                    accessibilityLabel: String(localized: "Exportar CSV"),
                    isEnabled: hasWords && !model.isBusy,
                    failure: model.failed == .csv ? DataSettingsView.exportFailure : nil,
                    action: model.exportCSV
                )
            }
            SettingsSection(String(localized: "Todos os dados")) {
                DataRow(
                    title: String(localized: "Exportação completa"),
                    description: String(localized: "Palavras, contextos, histórico e revisões em CSV"),
                    button: String(localized: "Exportar…"),
                    accessibilityLabel: String(localized: "Exportação completa"),
                    isEnabled: !model.isBusy,
                    failure: model.failed == .full ? DataSettingsView.exportFailure : nil,
                    action: model.exportFull
                )
            }
            SettingsBox {
                DataRow(
                    title: String(localized: "Apagar todos os dados"),
                    description: String(localized: "Remove vocabulário, histórico e revisões deste Mac"),
                    button: String(localized: "Apagar…"),
                    accessibilityLabel: String(localized: "Apagar todos os dados"),
                    isEnabled: !model.isBusy,
                    isDestructive: true,
                    failure: model.failed == .erase ? String(localized: "Não foi possível apagar os dados. Tente de novo.") : nil,
                    action: model.askToErase
                )
            }
        }
        .padding(SettingsForm.padding)
        .frame(width: SettingsForm.width, alignment: .topLeading)
        .modifier(EraseAllAlert(model: model))
    }

    /// AD-133: the failure line of an export row.
    static let exportFailure = String(localized: "Não foi possível exportar. Tente de novo.")
}

/// `a6-c` (criteria 18, 25; AD-070): the app icon, the title, the message, "Apagar tudo" in red and
/// "Cancelar". "Cancelar" is the default button (Return) and Esc cancels; only "Apagar tudo" erases.
private struct EraseAllAlert: ViewModifier {
    let model: DataSettingsModel

    func body(content: Content) -> some View {
        content
            .alert(
                String(localized: "Apagar todos os dados do Verbula?"),
                isPresented: Binding(
                    get: { model.erasure.isConfirming },
                    set: { if !$0 { model.cancelErase() } }
                )
            ) {
                Button(String(localized: "Apagar tudo"), role: .destructive, action: model.confirmErase)
                Button(String(localized: "Cancelar"), role: .cancel, action: model.cancelErase)
                    .keyboardShortcut(.defaultAction)
            } message: {
                Text(
                    String(localized: "Vocabulário, contextos, histórico e revisões de todos os idiomas serão removidos deste Mac. Não dá para desfazer.")
                        + "\n\n"
                        + String(localized: "Antes, você pode fazer a exportação completa.")
                )
            }
            .modifier(EscapeCancels(isActive: model.erasure.isConfirming, cancel: model.cancelErase))
    }
}

/// `.form-row` with a title, its description, a button at the trailing edge and, after a failure,
/// the AD-065 line under the description.
private struct DataRow: View {
    let title: String
    let description: String
    let button: String
    let accessibilityLabel: String
    let isEnabled: Bool
    var isDestructive = false
    let failure: String?
    let action: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13))
                    .foregroundStyle(isDestructive ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
                Text(description)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
                if let failure {
                    Label(failure, systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.orange)
                        .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // Only the enabled destructive label is tinted: an explicit style on the others would
            // override the dimming of a disabled button (`a6-vazio`).
            Button(action: action) {
                if isDestructive && isEnabled {
                    Text(button).foregroundStyle(.red)
                } else {
                    Text(button)
                }
            }
            .disabled(!isEnabled)
            .accessibilityLabel(accessibilityLabel)
        }
        .settingsRowPadding()
    }
}
