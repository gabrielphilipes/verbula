import Capabilities
import SwiftUI
import Translate
import Translation

/// P1 · Painel de tradução, S1 scope (canvas frames `p1-vazio` and `p1-b`, `.doan/canvases/2-panels.html`).
/// Direction control, ⇄, "Fixar", "Copiar tradução" and "Ouvir" are drawn but inert or disabled
/// until S2. Words are plain text, never clickable (AD-004).
struct TranslationPanelView: View {
    let controller: TranslationController
    let provider: AppleTranslationProvider
    let sourceField: SourceFieldHandle

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Divider()
            HStack(spacing: 0) {
                sourceColumn
                Divider()
                targetColumn
            }
            Divider()
            footer
        }
        .frame(width: TranslationPanel.contentSize.width, height: TranslationPanel.contentSize.height)
        // The titled panel uses a full-size content view; without this the hidden title bar's
        // safe area pushes the footer out of the fixed-size panel.
        .ignoresSafeArea()
        // AD-009: the session lives only inside this closure; each request re-runs the task.
        .translationTask(provider.configuration) { session in
            await provider.run(with: session)
        }
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack(spacing: 8) {
            Picker(String(localized: "Direção"), selection: .constant(controller.direction)) {
                Text(LanguageNames.direction(controller.pair.fromStudy)).tag(controller.pair.fromStudy)
                Text(LanguageNames.direction(controller.pair.fromNative)).tag(controller.pair.fromNative)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()

            Button {} label: {
                Image(systemName: "arrow.left.arrow.right")
            }
            .help(String(localized: "Inverter"))
            .accessibilityLabel(String(localized: "Inverter direção"))

            if let detected = controller.detectedLanguage {
                Text("detectado: \(LanguageNames.lowercased(detected))")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            Button {} label: {
                Label(String(localized: "Fixar"), systemImage: "pin")
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 40)
    }

    // MARK: Columns

    private var sourceColumn: some View {
        VStack(alignment: .leading, spacing: 8) {
            columnHeader(controller.direction.source)
            SourceTextField(
                handle: sourceField,
                accessibilityLabel: String(localized: "Texto em \(LanguageNames.lowercased(controller.direction.source))"),
                onChange: { text, pasted in controller.textChanged(text, pasted: pasted) }
            )
        }
        .padding(EdgeInsets(top: 16, leading: 18, bottom: 12, trailing: 18))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var targetColumn: some View {
        VStack(alignment: .leading, spacing: 8) {
            columnHeader(controller.direction.target)
            if let translation = controller.translation {
                ScrollView {
                    Text(translation)
                        .font(.system(size: 16))
                        .lineSpacing(5)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.automatic)
            } else if controller.showsIndicator {
                skeleton
            }
        }
        .padding(EdgeInsets(top: 16, leading: 18, bottom: 12, trailing: 18))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .textBackgroundColor).opacity(0.45))
    }

    private func columnHeader(_ language: Locale.Language) -> some View {
        Text(LanguageNames.uppercased(language))
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundStyle(.tertiary)
            .accessibilityAddTraits(.isHeader)
    }

    /// Frame `p1-carregando`: three bars at 92 %, 84 % and 58 % of the column width.
    private var skeleton: some View {
        GeometryReader { proxy in
            VStack(alignment: .leading, spacing: 14) {
                ForEach([0.92, 0.84, 0.58], id: \.self) { fraction in
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.primary.opacity(0.08))
                        .frame(width: proxy.size.width * fraction, height: 10)
                }
            }
            .padding(.top, 10)
        }
        .accessibilityElement()
        .accessibilityLabel(String(localized: "Traduzindo"))
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 14) {
            Button {} label: {
                Label(String(localized: "Copiar tradução"), systemImage: "doc.on.doc")
            }
            .disabled(true)

            Button {} label: {
                Label(String(localized: "Ouvir"), systemImage: "speaker.wave.2")
            }
            .disabled(true)

            Spacer(minLength: 0)

            HStack(spacing: 4) {
                Text(verbatim: "Esc")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 4))
                Text("fechar")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.tertiary)
            }
            .accessibilityElement(children: .combine)
        }
        .padding(.horizontal, 14)
        .frame(height: 40)
    }
}
