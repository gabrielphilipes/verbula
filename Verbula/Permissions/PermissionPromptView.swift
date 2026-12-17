import Capture
import SwiftUI

/// P5 · Pré-permissão (canvas frames `p5-b` and `p5-gravacao`, `.doan/canvases/2-panels.html`):
/// explains a permission before the system asks for it (criteria 9, 10, 18, 19). One view, two
/// variants (Acessibilidade, Gravação de Tela), each with the states "Primeiro uso"/"Primeira captura"
/// and "Permissão negada" (D7).
struct PermissionPromptView: View {
    let permission: Permission
    let state: PermissionPromptState
    /// "Agora não" / "Fechar" (and Esc): closes P5, nothing else.
    let onDismiss: () -> Void
    /// "Abrir Ajustes do Sistema".
    let onOpenSystemSettings: () -> Void

    /// `.win` width in the canvas.
    static let width: CGFloat = 540
    /// `.titlebar.compact` height: the content sits under the transparent title bar.
    private static let titleBarHeight: CGFloat = 30

    private var copy: PermissionPromptCopy { PermissionPromptCopy(permission) }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch state {
                case .firstUse: firstUseBody
                case .denied: deniedBody
                }
            }
            .padding(EdgeInsets(top: Self.titleBarHeight + 4, leading: 26, bottom: 18, trailing: 26))

            Rectangle()
                .fill(Color.primary.opacity(0.075))
                .frame(height: 1)
            actions
                .padding(.vertical, 12)
                .padding(.horizontal, 18)
        }
        .frame(width: Self.width)
        .fixedSize(horizontal: false, vertical: true)
        .background(Color(nsColor: .textBackgroundColor))
        // The title bar is transparent and its height is part of the top padding above.
        .ignoresSafeArea()
    }

    // MARK: States

    private var firstUseBody: some View {
        HStack(alignment: .top, spacing: 20) {
            VStack(alignment: .leading, spacing: 12) {
                title(copy.firstUseTitle)
                copy.reason
                    .font(.system(size: 13))
                    .lineSpacing(4)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 8) {
                    StepRow(marker: .number(1), text: Text("Clique em Abrir Ajustes do Sistema"))
                    StepRow(marker: .number(2), text: Text("Ative **Verbula** na lista"))
                    StepRow(marker: .number(3), text: copy.returnStep)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            SystemSettingsMock(title: copy.settingsSection, icon: copy.settingsIcon)
                .frame(width: 210)
        }
    }

    private var deniedBody: some View {
        VStack(alignment: .leading, spacing: 12) {
            title(copy.deniedTitle)
            VStack(alignment: .leading, spacing: 8) {
                StepRow(marker: .done, text: Text("Ajustes do Sistema abertos"))
                StepRow(marker: .number(2), text: copy.deniedEnableStep, isPending: true)
                StepRow(marker: .number(3), text: copy.returnStep, isPending: true)
            }
            HStack(spacing: 8) {
                Image(systemName: copy.fallbackSymbol)
                    .font(.system(size: 12))
                    .frame(width: 13, height: 13)
                copy.fallback
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .padding(.vertical, 8)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func title(_ text: Text) -> some View {
        text
            .font(.system(size: 17, weight: .bold))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: Actions

    private var actions: some View {
        HStack(spacing: 8) {
            if state == .firstUse {
                Label {
                    copy.privacy
                } icon: {
                    Image(systemName: "lock")
                        .font(.system(size: 11))
                }
                .labelStyle(PrivacyLabelStyle())
                .font(.system(size: 11.5))
                .foregroundStyle(.tertiary)
            }
            Spacer(minLength: 0)
            Button(state == .firstUse ? String(localized: "Agora não") : String(localized: "Fechar"), action: onDismiss)
                .keyboardShortcut(.cancelAction)
            Button(String(localized: "Abrir Ajustes do Sistema"), action: onOpenSystemSettings)
                .keyboardShortcut(.defaultAction)
        }
    }
}

/// Copy of each P5 variant, as drawn.
struct PermissionPromptCopy {
    let firstUseTitle: Text
    let reason: Text
    let returnStep: Text
    let settingsSection: String
    let settingsIcon: SettingsIcon
    let privacy: Text
    let deniedTitle: Text
    let deniedEnableStep: Text
    let fallback: Text
    let fallbackSymbol: String

    init(_ permission: Permission) {
        switch permission {
        case .accessibility:
            firstUseTitle = Text("Traduzir o que você seleciona em qualquer app")
            reason = Text("O macOS só deixa o Verbula ler a seleção com a permissão de Acessibilidade.")
            returnStep = Text("Volte e use o atalho de novo")
            settingsSection = String(localized: "Acessibilidade")
            settingsIcon = .symbol("accessibility")
            privacy = Text("Nenhum texto sai deste Mac")
            deniedTitle = Text("A seleção ainda não está liberada")
            deniedEnableStep = Text("Ative **Verbula** em Privacidade e Segurança › Acessibilidade")
            fallback = Text("Sem a permissão, copie o texto e use o menu Serviços › Traduzir com Verbula.")
            fallbackSymbol = "doc.on.doc"
        case .screenRecording:
            firstUseTitle = Text("Traduzir o que aparece na tela")
            reason = Text("Para ler texto de imagens, vídeos e PDFs escaneados, o macOS pede a permissão de Gravação de Tela. O Verbula só lê a área que você marcar.")
            returnStep = Text("Reabra o Verbula quando o macOS pedir")
            settingsSection = String(localized: "Gravação de Tela")
            // `#i-record`: a monitor with a dot, drawn (no SF Symbol matches it).
            settingsIcon = .record
            privacy = Text("Nenhuma captura sai deste Mac")
            deniedTitle = Text("A captura da tela ainda não está liberada")
            deniedEnableStep = Text("Ative **Verbula** em Privacidade e Segurança › Gravação de Tela")
            fallback = Text("Sem a permissão, texto que dá para selecionar ainda pode ser traduzido com Traduzir…")
            fallbackSymbol = "translate"
        }
    }
}

/// `.steps li`: a 20 pt circle (number or check) and the step text.
private struct StepRow: View {
    enum Marker {
        case number(Int)
        case done
    }

    let marker: Marker
    let text: Text
    var isPending = false

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            circle
            text
                .font(.system(size: 13))
                .foregroundStyle(isPending ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
                // `.steps li` line height 1.4 (18.2 pt) when a step wraps (`p5-gravacao` step 3).
                .lineSpacing(1.5)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var circle: some View {
        switch marker {
        case .number(let number):
            Text("\(number)")
                .font(.system(size: 11.5, weight: .bold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 20, height: 20)
                .background(Color.accentColor.opacity(0.11), in: Circle())
                .accessibilityLabel(Text("Etapa \(number)"))
        case .done:
            Image(systemName: "checkmark")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Color.green)
                .frame(width: 20, height: 20)
                .background(Color.green.opacity(0.14), in: Circle())
                .accessibilityLabel(Text("Feito"))
        }
    }
}

/// The icon of the System Settings section drawn in P5.
enum SettingsIcon {
    case symbol(String)
    case record
}

/// `.sys-mock`: a simplified drawing of the System Settings list, not a real control.
private struct SystemSettingsMock: View {
    let title: String
    let icon: SettingsIcon

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                switch icon {
                case .symbol(let name):
                    Image(systemName: name)
                        .font(.system(size: 12))
                        .frame(width: 13, height: 13)
                case .record:
                    PanelIcon(symbol: .record, size: 13)
                }
                Text(title)
                    .fontWeight(.semibold)
                Spacer(minLength: 0)
            }
            .foregroundStyle(.secondary)
            .padding(.vertical, 8)
            .padding(.horizontal, 12)
            .background(Color.primary.opacity(0.04))
            Rectangle().fill(Color.primary.opacity(0.15)).frame(height: 1)

            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 5)
                    .fill(Color.primary.opacity(0.09))
                    .frame(width: 20, height: 20)
                Text("Outro app")
                    .foregroundStyle(.tertiary)
                Spacer(minLength: 0)
                MockToggle(isOn: true)
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 12)
            Rectangle().fill(Color.primary.opacity(0.075)).frame(height: 1)

            HStack(spacing: 10) {
                AppIconMark()
                Text("Verbula")
                    .fontWeight(.bold)
                Spacer(minLength: 0)
                MockToggle(isOn: false)
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 12)
            .overlay {
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(Color.accentColor, lineWidth: 2)
            }
        }
        .font(.system(size: 12))
        .background(Color(nsColor: .textBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color.primary.opacity(0.15), lineWidth: 1)
        }
        .accessibilityHidden(true)
    }
}

/// `.toggle`, drawn (32 × 18).
private struct MockToggle: View {
    let isOn: Bool

    var body: some View {
        Capsule()
            .fill(isOn ? Color.accentColor : Color.primary.opacity(0.09))
            .overlay(alignment: isOn ? .trailing : .leading) {
                Circle()
                    .fill(.white)
                    .shadow(color: .black.opacity(0.3), radius: 1, y: 1)
                    .frame(width: 14, height: 14)
                    .padding(2)
            }
            .frame(width: 32, height: 18)
    }
}

/// `.app-icon` at 20 pt: the brand gradient with a serif "V".
private struct AppIconMark: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 5)
            .fill(LinearGradient(
                stops: [
                    .init(color: Color(red: 0x7A / 255, green: 0x6C / 255, blue: 0xF0 / 255), location: 0),
                    .init(color: .brand, location: 0.6),
                    .init(color: Color(red: 0x3F / 255, green: 0x30 / 255, blue: 0xB8 / 255), location: 1),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ))
            .frame(width: 20, height: 20)
            .overlay {
                Text(verbatim: "V")
                    .font(.system(size: 12, weight: .semibold, design: .serif))
                    .foregroundStyle(.white)
            }
    }
}

/// Lock icon and text 6 pt apart, as `.perm-actions .muted`.
private struct PrivacyLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon
            configuration.title
        }
    }
}
