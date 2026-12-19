import Lexicon
import Study
import SwiftUI
import Translate

/// P2 · Card da palavra (canvas frames `p2-a` and `p2-salva`, `.doan/canvases/2-panels.html`),
/// 340 pt wide, in a popover anchored on the clicked word: the header (lemma, class, isolated
/// translation, the "nesta frase" line, "Ouvir"/"Lento"), the "DICIONÁRIO" and "EXPLICAÇÃO"
/// sections of `WordCard.sections`, the saved line and the footer with "Salvar". Model text is drawn
/// only through `GeneratedBadgeLabel`, which carries the "gerado no dispositivo" badge (criterion 16).
struct WordCardView: View {
    let model: WordCardModel
    /// The card's own translator; its session lives in this view's `.translationTask` (AD-009).
    let provider: AppleTranslationProvider
    let speech: SpeechController
    let close: () -> Void
    /// "Ver só “<verbo>”" of a phrasal card (criterion 30); `nil` hides the line.
    var showVerb: (() -> Void)? = nil

    static let width: CGFloat = 340
    /// Canvas `.btn`: 24 pt tall, between the regular and large control sizes (as P1's "Baixar").
    private static let buttonPadding: CGFloat = 2

    var body: some View {
        let card = model.shownCard
        VStack(alignment: .leading, spacing: 0) {
            header(card)
            ForEach(card.sections.filter { $0.kind != .senseInSentence }, id: \.kind) { section in
                Divider()
                sectionView(section)
            }
            if let saved = model.saved {
                Divider()
                savedLine(saved)
            }
            Divider()
            footer
        }
        .frame(width: Self.width, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .translationTask(provider.configuration) { session in
            await provider.run(with: session)
        }
        .onExitCommand(perform: close)
    }

    // MARK: Header

    private func header(_ card: WordCard) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(card.title)
                    .font(.system(size: 26, weight: .semibold, design: .serif))
                    .textSelection(.enabled)
                    .accessibilityAddTraits(.isHeader)
                if let partOfSpeech = card.partOfSpeech {
                    Text(WordCardFormatting.name(of: partOfSpeech))
                        .font(.system(size: 12))
                        .italic()
                        .foregroundStyle(.secondary)
                }
            }
            translation
                .padding(.top, 6)
            // Criterion 12 (AD-058): "nesta frase: <sentido>", smaller and grey, with the badge.
            if let sense = card.sections.first(where: { $0.kind == .senseInSentence }) {
                GeneratedBadgeLabel(section: sense) {
                    Text(String(localized: "nesta frase: \(sense.text)"))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 3)
            }
            if let request = model.speech {
                HStack(spacing: 6) {
                    Button {
                        speech.toggle(request, for: .cardListen)
                    } label: {
                        Label(String(localized: "Ouvir"), systemImage: "speaker.wave.2")
                            .padding(.vertical, Self.buttonPadding)
                            .padding(.horizontal, 3)
                    }
                    Button {
                        speech.toggleSlow(request, for: .cardSlow)
                    } label: {
                        Label(String(localized: "Lento"), systemImage: "tortoise")
                            .padding(.vertical, Self.buttonPadding)
                            .padding(.horizontal, 3)
                    }
                }
                .padding(.top, 10)
            }
            if let showVerb, let verb = model.lookup.target.phrasalVerb {
                // Criterion 30 (AD-059): after "Ouvir" and "Lento" in the Tab order (criterion 42).
                Button(String(localized: "Ver só “\(verb.title)”"), action: showVerb)
                    .buttonStyle(.link)
                    .font(.system(size: 12))
                    .padding(.top, 10)
            }
        }
        .padding(EdgeInsets(top: 16, leading: 16, bottom: 12, trailing: 16))
    }

    /// Criterion 6: the isolated translation; a bar while it is late (common Loading state).
    @ViewBuilder
    private var translation: some View {
        if let translation = model.card.translation {
            Text(translation)
                .font(.system(size: 14))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            RoundedRectangle(cornerRadius: 4)
                .fill(Color.primary.opacity(model.showsIndicator ? 0.08 : 0))
                .frame(width: 150, height: 8)
                .frame(height: 17)
                .accessibilityLabel(String(localized: "Traduzindo"))
        }
    }

    // MARK: Sections

    /// `.card-sec`: "DICIONÁRIO" (criterion 13) or "EXPLICAÇÃO" (criterion 14).
    @ViewBuilder
    private func sectionView(_ section: WordCardSection) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            switch section.kind {
            case .dictionary:
                sectionTitle(String(localized: "DICIONÁRIO"))
                Text(section.text)
                    .font(.system(size: 12.5))
                    .lineSpacing(2.5)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            case .explanation, .senseInSentence:
                GeneratedBadgeLabel(section: section) {
                    sectionTitle(String(localized: "EXPLICAÇÃO"))
                } content: {
                    ExplanationBody(section: section, showsSkeleton: model.showsGeneratedSkeleton)
                }
            }
        }
        .padding(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: Saved

    /// `p2-salva`: "✓ No vocabulário desde 9 dez · 2 contextos".
    private func savedLine(_ saved: SavedWord) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "checkmark")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.savedGreen)
                .accessibilityHidden(true)
            Text(WordCardFormatting.savedLine(saved))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .padding(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 8) {
            // Criteria 43, 44 (AD-065): why "Salvar" is off, or that the last save failed.
            if let message = model.message {
                Text(message)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if model.saved == nil {
                saveButton
            } else {
                addContextButton
            }
        }
        .padding(EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16))
    }

    /// Criteria 8, 9: disabled until both translations arrived; the indicator after 300 ms.
    private var saveButton: some View {
        Button(action: model.save) {
            HStack(spacing: 6) {
                if model.isWaiting && model.showsIndicator {
                    ProgressView()
                        .controlSize(.mini)
                } else {
                    Image(systemName: "plus")
                }
                Text("Salvar")
            }
            .padding(.vertical, Self.buttonPadding)
        }
        .buttonStyle(PrimaryButtonStyle())
        .disabled(!model.canSave)
    }

    /// `p2-salva` (Q11): adds this sentence as a context, or says it is already one (criterion 22).
    private var addContextButton: some View {
        Button(action: model.save) {
            Label {
                Text(model.contextAlreadySaved
                     ? String(localized: "Salva · este contexto já está guardado")
                     : String(localized: "Salva · adicionar este contexto"))
            } icon: {
                Image(systemName: "checkmark")
            }
        }
        .buttonStyle(SavedButtonStyle())
        .disabled(!model.canSave)
    }
}

/// `.btn.primary` of the canvas: white label on the accent colour, 24 pt tall. Drawn by hand so it
/// stays blue in the popover of the non-activating panel, where `.borderedProminent` turns white
/// while the window is not key (review N2).
private struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .frame(height: 24)
            .background(Color(nsColor: .controlAccentColor), in: RoundedRectangle(cornerRadius: 6))
            .overlay {
                if configuration.isPressed {
                    RoundedRectangle(cornerRadius: 6).fill(.black.opacity(0.15))
                }
            }
            .shadow(color: .black.opacity(0.3), radius: 0.5, y: 0.5)
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(Rectangle())
    }
}

/// `.saved-btn` of the canvas: green label on the green tint, no border, 24 pt tall.
private struct SavedButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13))
            .foregroundStyle(Color.savedGreen)
            .padding(.horizontal, 12)
            .frame(height: 24)
            .background(Color.savedGreenTint, in: RoundedRectangle(cornerRadius: 6))
            .opacity(configuration.isPressed ? 0.75 : (isEnabled ? 1 : 0.6))
            .contentShape(Rectangle())
    }
}

/// The only way the card draws model text (Must never "Conteúdo gerado sem selo", criterion 16): the
/// text, or the section title, followed by the "gerado no dispositivo" badge of a generated section.
private struct GeneratedBadgeLabel<Title: View, Content: View>: View {
    let section: WordCardSection
    let title: Title
    let content: Content

    init(section: WordCardSection, @ViewBuilder title: () -> Title, @ViewBuilder content: () -> Content) {
        self.section = section
        self.title = title()
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // The badge beside the text when both fit on one line, under it otherwise.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    title.fixedSize()
                    if section.showsGeneratedBadge { GeneratedBadge() }
                }
                VStack(alignment: .leading, spacing: 3) {
                    title
                    if section.showsGeneratedBadge { GeneratedBadge() }
                }
            }
            content
        }
    }
}

extension GeneratedBadgeLabel where Content == EmptyView {
    /// A one-line text with the badge beside it ("nesta frase").
    init(section: WordCardSection, @ViewBuilder text: () -> Title) {
        self.init(section: section, title: text) { EmptyView() }
    }
}

/// `.ai-badge`: "gerado no dispositivo" in the brand colour on its tint. Also used by the J2 detail.
struct GeneratedBadge: View {
    /// "gerado no dispositivo · editável" in the J2 edit (2b criterion 19).
    var editable = false

    var body: some View {
        Text(editable ? String(localized: "gerado no dispositivo · editável") : String(localized: "gerado no dispositivo"))
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(Color.brand)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(Color.brandTint, in: RoundedRectangle(cornerRadius: 4))
    }
}

/// `.gen` of `p2-a`: paragraphs, the examples as an italic list, the brand caret while it streams
/// and two skeleton lines until it finishes (common Loading state, after 300 ms).
private struct ExplanationBody: View {
    let section: WordCardSection
    let showsSkeleton: Bool

    var body: some View {
        let blocks = ExplanationText.blocks(of: section.text)
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { index, block in
                let last = index == blocks.count - 1 && section.isStreaming
                switch block {
                case .paragraph(let text):
                    line(Text(text), caret: last)
                        .foregroundStyle(.primary)
                case .example(let text):
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        // `<li>` of the canvas: a black disc, larger than the text's "•".
                        Text("•")
                            .font(.system(size: 17))
                            .foregroundStyle(.primary)
                            .accessibilityHidden(true)
                        line(Text(text).italic().foregroundStyle(.secondary), caret: last)
                    }
                    .padding(.leading, 4)
                }
            }
            if section.isStreaming && showsSkeleton {
                VStack(alignment: .leading, spacing: 7) {
                    skeleton(width: 0.7)
                    skeleton(width: 0.45)
                }
                .padding(.top, blocks.isEmpty ? 0 : 2)
                .accessibilityLabel(String(localized: "Gerando"))
            }
        }
        .font(.system(size: 12.5))
        .lineSpacing(3.5)
        .textSelection(.enabled)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func line(_ text: Text, caret: Bool) -> some View {
        (caret ? text + Text(" ") + Text(Image(systemName: "rectangle.portrait.fill")).foregroundStyle(Color.brand.opacity(0.8)).font(.system(size: 11)) : text)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func skeleton(width: CGFloat) -> some View {
        GeometryReader { proxy in
            RoundedRectangle(cornerRadius: 4)
                .fill(Color.primary.opacity(0.08))
                .frame(width: proxy.size.width * width, height: 8)
        }
        .frame(height: 8)
    }
}
