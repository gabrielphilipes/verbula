import Lexicon
import Study
import SwiftUI
import Translate

/// P2 · Card da palavra (canvas frames `p2-a` and `p2-salva`, `.doan/canvases/2-panels.html`),
/// 340 pt wide, in a popover anchored on the clicked word. S1 draws the header (lemma, class,
/// isolated translation, "Ouvir"/"Lento"), the saved line and "Salvar"; the "nesta frase" line goes
/// under the translation and the "DICIONÁRIO" and "EXPLICAÇÃO" sections go between the header and
/// the saved line (S2), each with a divider on top.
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
        VStack(alignment: .leading, spacing: 0) {
            header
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

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(model.card.title)
                    .font(.system(size: 26, weight: .semibold, design: .serif))
                    .textSelection(.enabled)
                    .accessibilityAddTraits(.isHeader)
                if let partOfSpeech = model.card.partOfSpeech {
                    Text(WordCardFormatting.name(of: partOfSpeech))
                        .font(.system(size: 12))
                        .italic()
                        .foregroundStyle(.secondary)
                }
            }
            translation
                .padding(.top, 6)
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
        .buttonStyle(.borderedProminent)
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
