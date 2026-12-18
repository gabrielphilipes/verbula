import Capabilities
import Lexicon
import Study
import SwiftUI
import Translate
import Translation

/// What the panel's buttons ask `PanelController` to do.
struct PanelActions {
    let copy: @MainActor () -> Void
    /// The author pasted into the field: the text is now typed/pasted, whatever opened P1.
    let textPasted: @MainActor () -> Void
    /// The field's text changed (typed or pasted): an open card belongs to the old text.
    let textChanged: @MainActor () -> Void
    /// A word of the completed translation was clicked: its side, rect and text view (2a criterion 3).
    let openWord: @MainActor (WordTarget, TextSide, NSRect, NSView) -> Void
    let togglePin: @MainActor () -> Void
}

/// P1 · Painel de tradução (canvas frames `p1-b`, `p1-modelo`, `p1-vazio`, `p1-carregando` and
/// `p1-falha`, `.doan/canvases/2-panels.html`). Since phase 2a the words of the column in the study
/// language are clickable once the translation is complete, saved words are underlined and the
/// footer explains the underline (2a criteria 1-4, 28).
struct TranslationPanelView: View {
    let controller: TranslationController
    let provider: AppleTranslationProvider
    let sourceField: SourceFieldHandle
    let state: PanelState
    let speech: SpeechController
    let cards: WordCardController
    let words: PanelWords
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
                    actions.textChanged()
                    controller.textChanged(text, pasted: pasted)
                    if pasted { actions.textPasted() }
                },
                marks: marks(for: .source),
                onWordClick: { target, rect, view in actions.openWord(target, .source, rect, view) }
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
            // The source field's font and line pitch, so both columns line up and the words of a
            // translation into the study language can be clicked (2a criterion 1).
            WordReadingText(
                text: translation,
                marks: marks(for: .target),
                accessibilityLabel: String(localized: "Tradução em \(LanguageNames.lowercased(controller.direction.target))"),
                onWordClick: { target, rect, view in actions.openWord(target, .target, rect, view) }
            )
        } else if controller.showsIndicator {
            skeleton
        }
    }

    // MARK: Clickable words (phase 2a)

    /// The column in the study language, its words and the saved ones, once the translation is
    /// complete (criteria 1, 2, 4, 28); `nil` while translating, failed, edited or without a study language.
    private var clickable: (side: TextSide, targets: [WordTarget], saved: [NSRange])? {
        guard let completed = controller.completedTranslation,
              let studyLanguageID = words.context().studyLanguageID,
              let side = WordTarget.clickableSide(of: completed.direction, study: controller.pair.study)
        else { return nil }
        let text = side == .source ? controller.sourceText : completed.translatedText
        let targets = words.targets(in: text, language: controller.pair.study)
        let saved = SavedWordMarks.ranges(
            of: targets,
            savedKeys: words.vocabulary.savedKeys(studyLanguageID: studyLanguageID)
        )
        return (side, targets, saved)
    }

    private func marks(for side: TextSide) -> WordMarks {
        guard let clickable, clickable.side == side else { return WordMarks() }
        return WordMarks(
            targets: clickable.targets,
            saved: clickable.saved,
            active: cards.activeRanges(in: side.panelAnchor)
        )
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
            .background(Color.orangeTint, in: RoundedRectangle(cornerRadius: 8))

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

            // 2a criterion 28: the legend only when the text has a saved word.
            if clickable?.saved.isEmpty == false {
                savedLegend
            }

            // Criterion 19: only the two shortcuts; "⌘↩ copiar e fechar" once a translation exists.
            if controller.translation != nil {
                shortcutHint(key: "⌘↩", label: String(localized: "copiar e fechar"))
            }

            shortcutHint(key: "Esc", label: String(localized: "fechar"))
        }
        .padding(.horizontal, 14)
        .frame(height: 40)
    }

    /// `p1-b`: "sublinhado já está no vocabulário", the first word with the saved underline.
    private var savedLegend: some View {
        HStack(spacing: 4) {
            Text("sublinhado")
                .padding(.bottom, 1)
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(Color.brand)
                        .frame(height: 1.5)
                }
            Text("já está no vocabulário")
        }
        .font(.system(size: 11.5))
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .combine)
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
