import Capabilities
import SwiftUI
import Translate
import Translation

/// What the panel's buttons ask `PanelController` to do.
struct PanelActions {
    let copy: @MainActor () -> Void
    let togglePin: @MainActor () -> Void
}

/// P1 · Painel de tradução (canvas frames `p1-b`, `p1-modelo`, `p1-vazio`, `p1-carregando` and
/// `p1-falha`, `.doan/canvases/2-panels.html`). Words are plain text, never clickable, and the
/// vocabulary underline and legend are left out until phase 2 (AD-004, criterion 19).
struct TranslationPanelView: View {
    let controller: TranslationController
    let provider: AppleTranslationProvider
    let sourceField: SourceFieldHandle
    let state: PanelState
    let speech: SpeechController
    let actions: PanelActions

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
            Picker(String(localized: "Direção"), selection: directionChoice) {
                Text(LanguageNames.direction(controller.pair.fromStudy)).tag(controller.pair.fromStudy)
                Text(LanguageNames.direction(controller.pair.fromNative)).tag(controller.pair.fromNative)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .accessibilityLabel(String(localized: "Direção da tradução"))

            Button {
                controller.swapDirection()
            } label: {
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

            pinButton
        }
        .padding(.horizontal, 12)
        .frame(height: 40)
        // Criterion 14: a pinned panel is dragged by its top bar.
        .background {
            Color.clear
                .contentShape(Rectangle())
                .gesture(WindowDragGesture(), isEnabled: state.isPinned)
        }
    }

    /// Criterion 11: the choice goes to the controller, which keeps it over detection.
    private var directionChoice: Binding<TranslationDirection> {
        Binding(
            get: { controller.direction },
            set: { controller.chooseDirection($0) }
        )
    }

    /// "Fixar" / "Fixado" (pinned look of `p1-b`: accent tint, accent label, no border).
    @ViewBuilder
    private var pinButton: some View {
        if state.isPinned {
            Button(action: actions.togglePin) {
                Label(String(localized: "Fixado"), systemImage: "pin.fill")
                    .foregroundStyle(Color.accentColor)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.accentColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 6))
            }
            .buttonStyle(.plain)
            .accessibilityHint(String(localized: "O painel fica aberto ao clicar fora. Ative para desafixar."))
        } else {
            Button(action: actions.togglePin) {
                Label(String(localized: "Fixar"), systemImage: "pin")
            }
            .accessibilityHint(String(localized: "Mantém o painel aberto ao clicar fora."))
        }
    }

    // MARK: Columns

    private var sourceColumn: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                columnHeader(controller.direction.source)
                Spacer(minLength: 0)
                if let request = controller.sourceSpeech {
                    headerIcon("speaker.wave.2", label: String(localized: "Ouvir o texto de origem")) {
                        speech.toggle(request, for: .sourceIcon)
                    }
                }
            }
            .frame(height: 14)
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
            if controller.pairUnsupported {
                // Graceful degradation: the system cannot translate the pair, the section disappears.
                EmptyView()
            } else {
                HStack(spacing: 8) {
                    columnHeader(controller.direction.target)
                    Spacer(minLength: 0)
                    if controller.translation != nil {
                        headerIcon("doc.on.doc", label: String(localized: "Copiar tradução"), action: actions.copy)
                            .disabled(!controller.canCopy)
                    }
                }
                .frame(height: 14)
                targetContent
            }
        }
        .padding(EdgeInsets(top: 16, leading: 18, bottom: 12, trailing: 18))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .textBackgroundColor).opacity(0.45))
    }

    @ViewBuilder
    private var targetContent: some View {
        if controller.modelMissing {
            modelMissingNotice
        } else if let translation = controller.translation {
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

    /// Frame `p1-modelo` (criterion 17): pending action with the cause and "Baixar".
    private var modelMissingNotice: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 14))
                    .foregroundStyle(.orange)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Os modelos de tradução \(LanguageNames.capitalized(controller.pair.study)) ↔ \(LanguageNames.capitalized(controller.pair.native)) ainda não foram baixados neste Mac.")
                        .font(.system(size: 12.5))
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Button(String(localized: "Baixar")) {
                        controller.downloadModels()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(controller.isPreparingModels)
                    .accessibilityLabel(String(localized: "Baixar os modelos de tradução"))
                }
            }
            .padding(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))

            Text("O download é feito pelo fluxo do sistema; o texto colado continua no painel.")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Small icon button of a column header (speaker in the source, copy in the target). Kept out
    /// of the Tab order: "Ouvir" and "Copiar tradução" in the footer do the same (criterion 20).
    private func headerIcon(_ systemImage: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 12))
                .foregroundStyle(.tertiary)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .help(label)
        .accessibilityLabel(label)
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
            if !controller.pairUnsupported {
                Button(action: actions.copy) {
                    Label(String(localized: "Copiar tradução"), systemImage: "doc.on.doc")
                }
                .disabled(!controller.canCopy)
            }

            if controller.showsListenButton {
                Button {
                    if let request = controller.studySpeech {
                        speech.toggle(request, for: .listenButton)
                    }
                } label: {
                    Label(String(localized: "Ouvir"), systemImage: "speaker.wave.2")
                }
                .disabled(controller.studySpeech == nil)
                .accessibilityLabel(String(localized: "Ouvir o texto em \(LanguageNames.lowercased(controller.pair.study))"))
            }

            Spacer(minLength: 0)

            // Criterion 19: only the two shortcuts; "⌘↩ copiar e fechar" once a translation exists.
            if controller.translation != nil {
                shortcutHint(key: "⌘↩", label: String(localized: "copiar e fechar"))
            }

            shortcutHint(key: "Esc", label: String(localized: "fechar"))
        }
        .padding(.horizontal, 14)
        .frame(height: 40)
    }

    private func shortcutHint(key: String, label: String) -> some View {
        HStack(spacing: 4) {
            Text(verbatim: key)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 1)
                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 4))
            Text(label)
                .font(.system(size: 11.5))
                .foregroundStyle(.tertiary)
        }
        .accessibilityElement(children: .combine)
    }
}
