import Capabilities
import SwiftUI
import Translate
import Translation

/// What the panel's buttons ask `PanelController` to do.
struct PanelActions {
    let copy: @MainActor () -> Void
    /// The author pasted into the field: the text is now typed/pasted, whatever opened P1.
    let textPasted: @MainActor () -> Void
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
                PanelIcon(symbol: .swap)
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
                Label(String(localized: "Fixado"), systemImage: "pin")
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
                    headerIcon(label: String(localized: "Ouvir o texto de origem")) {
                        speech.toggle(request, for: .sourceIcon)
                    } icon: {
                        Image(systemName: "speaker.wave.2")
                            .font(.system(size: 12))
                    }
                }
            }
            .frame(height: 14)
            SourceTextField(
                handle: sourceField,
                accessibilityLabel: String(localized: "Texto em \(LanguageNames.lowercased(controller.direction.source))"),
                onChange: { text, pasted in
                    controller.textChanged(text, pasted: pasted)
                    if pasted { actions.textPasted() }
                }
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
                        headerIcon(label: String(localized: "Copiar tradução"), action: actions.copy) {
                            PanelIcon(symbol: .copy, size: 13)
                        }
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
                    .lineSpacing(Self.translationLineSpacing)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, Self.translationTopInset)
            }
            .scrollIndicators(.automatic)
        } else if controller.showsIndicator {
            skeleton
        }
    }

    /// Line pitch of the source field (canvas line height 1.6, 25.6 pt). SwiftUI's `Text` lays SF Pro
    /// 16 out on a 19.2 pt line, taller than the 18 pt `NSTextView` line, so it needs less spacing.
    private static let translationLineSpacing: CGFloat = 16 * 1.6 - 19.2
    /// The CSS half-leading above the first line, so it lines up with the source column's.
    private static let translationTopInset: CGFloat = 4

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
                        // Canvas line height 1.45 (18.1 pt) on SwiftUI's 15 pt line, half above and below.
                        .lineSpacing(3.1)
                        .padding(.vertical, 1.55)
                        .fixedSize(horizontal: false, vertical: true)
                    Button {
                        controller.downloadModels()
                    } label: {
                        // Canvas `.btn`: 24 pt tall, between the regular and large control sizes.
                        Text("Baixar")
                            .padding(.vertical, 1.75)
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
                // Canvas line height 1.45 (16.7 pt) on SwiftUI's 13.8 pt line, half above and below.
                .lineSpacing(2.9)
                .padding(.vertical, 1.45)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Small icon button of a column header (speaker in the source, copy in the target). Kept out
    /// of the Tab order: "Ouvir tradução" and "Copiar tradução" in the footer do the same (criterion 20).
    private func headerIcon(
        label: String,
        action: @escaping () -> Void,
        @ViewBuilder icon: () -> some View
    ) -> some View {
        Button(action: action) {
            icon()
                .foregroundStyle(.secondary)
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
            .foregroundStyle(.secondary)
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
            // Canvas: 10 pt above the first bar, collapsed with the header's 8 pt margin.
            .padding(.top, 2)
        }
        .accessibilityElement()
        .accessibilityLabel(String(localized: "Traduzindo"))
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 14) {
            if !controller.pairUnsupported {
                Button(action: actions.copy) {
                    Label {
                        Text("Copiar tradução")
                    } icon: {
                        PanelIcon(symbol: .copy)
                    }
                }
                .disabled(!controller.canCopy)
            }

            if controller.showsListenButton {
                Button {
                    if let request = controller.translationSpeech {
                        speech.toggle(request, for: .listenButton)
                    }
                } label: {
                    Label(String(localized: "Ouvir tradução"), systemImage: "speaker.wave.2")
                }
                .disabled(controller.translationSpeech == nil)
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
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}
