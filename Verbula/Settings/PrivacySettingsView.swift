import Capture
import SwiftUI

/// The permission state A5 shows. Read through `PermissionGate` (AD-022), never prompting, and read
/// again each time the settings window becomes key (criterion 33).
@MainActor
@Observable
final class PrivacySettingsModel {
    private(set) var granted: Set<Permission> = []
    private let gate: PermissionGate
    private let openSystemSettings: (Permission) -> Void

    init(gate: PermissionGate, openSystemSettings: @escaping (Permission) -> Void) {
        self.gate = gate
        self.openSystemSettings = openSystemSettings
        refresh()
    }

    func refresh() {
        granted = Set(Permission.allCases.filter { gate.isGranted($0) })
    }

    func open(_ permission: Permission) {
        openSystemSettings(permission)
    }
}

/// A5 · Privacidade (canvas frame `a5-a`, `.doan/canvases/4-settings.html`; criteria 33, 34).
struct PrivacySettingsView: View {
    let model: PrivacySettingsModel

    var body: some View {
        VStack(alignment: .leading, spacing: SettingsForm.blockSpacing) {
            hero
            SettingsSection(
                String(localized: "Permissões"),
                footer: String(localized: "Cada permissão é pedida só no primeiro uso do recurso.")
            ) {
                PermissionRow(permission: .screenRecording, model: model)
                SettingsRowDivider()
                PermissionRow(permission: .accessibility, model: model)
            }
        }
        .padding(SettingsForm.padding)
        .frame(width: SettingsForm.width, alignment: .topLeading)
    }

    /// `.priv-hero`: lock in the accent colour, bold line and explanation.
    private var hero: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "lock")
                .font(.system(size: 22))
                .foregroundStyle(Color.accentColor)
                .frame(width: 26, height: 26)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text("Nenhum texto sai deste Mac.")
                    .font(.system(size: 14, weight: .semibold))
                Text("Tradução, OCR, explicações e palavras salvas ficam no seu Mac. Sem conta, sem telemetria, sem servidor.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(nsColor: .separatorColor).opacity(0.5)))
        .accessibilityElement(children: .combine)
    }
}

private struct PermissionRow: View {
    let permission: Permission
    let model: PrivacySettingsModel

    private var isGranted: Bool { model.granted.contains(permission) }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: isGranted ? "checkmark.circle" : "exclamationmark.triangle")
                .font(.system(size: 16))
                .foregroundStyle(isGranted ? Color.green : Color.orange)
                .frame(width: 18, height: 18)
                .accessibilityHidden(true)
            SettingsRowLabel(title: permission.settingsTitle, description: permission.settingsDetail)
                .accessibilityElement(children: .combine)
                .accessibilityValue(isGranted ? String(localized: "Permitida") : String(localized: "Não permitida"))
            if isGranted {
                Text("Permitida")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color(red: 0x1D / 255, green: 0x7A / 255, blue: 0x34 / 255))
                    .padding(.horizontal, 6)
                    .frame(height: 18)
                    .background(Color.green.opacity(0.14), in: RoundedRectangle(cornerRadius: 4))
                    .accessibilityHidden(true)
            } else {
                Button { model.open(permission) } label: {
                    // Canvas `.btn`: 12 pt each side (172 pt here), so the description wraps as drawn.
                    Text("Abrir Ajustes do Sistema")
                        .padding(.horizontal, 3)
                }
                .accessibilityHint(String(localized: "Abre a lista de \(permission.settingsTitle) em Privacidade e Segurança"))
            }
        }
        .settingsRowPadding()
    }
}

private extension Permission {
    var settingsTitle: String {
        switch self {
        case .screenRecording: String(localized: "Gravação de Tela")
        case .accessibility: String(localized: "Acessibilidade")
        }
    }

    var settingsDetail: String {
        switch self {
        case .screenRecording: String(localized: "Usada para capturar da tela (OCR)")
        case .accessibility:
            String(localized: "Usada para ler o texto selecionado em outros apps. Sem ela, use o menu Serviços ou cole o texto")
        }
    }
}
