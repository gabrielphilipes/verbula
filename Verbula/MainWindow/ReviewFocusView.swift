import AppKit
import Capabilities
import Lexicon
import Study
import SwiftUI
import Translate

/// The J1 focus session (canvas frames `j1-b`, `j1-b-verso`, `j1-b-captura`, `j1-b-fim`; criteria 5,
/// 10–17, 43, 47, 48, 61, 62): the sidebar is collapsed (`MainWindowView`), the toolbar shows
/// "Revisão · <idioma>", the progress dots, "<i> de <n>" and "Sair do foco"; the body shows the
/// front, the back with the four answers, or the end of the session.
struct ReviewFocusView: View {
    let flow: ReviewFlow
    let session: ReviewSession
    let pair: LanguagePair
    let capabilities: LanguageCapabilities

    /// "Ouvir" and "Lento" of the back, separate from P1's, the cards' and the J2's.
    @State private var speech = SpeechController()

    private var vocabulary: Vocabulary { flow.reviews.vocabulary }

    var body: some View {
        Group {
            switch session.phase {
            case .finished:
                if let summary = session.summary {
                    ReviewSummaryCard(flow: flow, summary: summary)
                }
            case .front, .back:
                if let wordID = session.currentWordID,
                   let word = vocabulary.vocabularyWord(id: wordID, studyLanguageID: session.studyLanguageID) {
                    ReviewCardView(
                        session: session,
                        word: word,
                        context: frontContext(of: word),
                        pair: pair,
                        vocabulary: vocabulary,
                        speech: speech,
                        voiceLanguage: capabilities.voiceLanguage(for: pair.study),
                        answer: flow.answer
                    )
                    .id(session.position)
                } else {
                    Color.clear
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.reviewContent)
        .navigationTitle(ReviewFormatting.focusTitle(pair))
        .navigationSubtitle(
            session.phase == .finished ? String(localized: "Sessão concluída") : String(localized: "Modo foco")
        )
        .toolbar { toolbar }
        // Criterion 48: a word deleted in the J2 during the session is skipped.
        .onChange(of: vocabulary.revision) { _, _ in flow.dropMissingWords() }
        // Criterion 61: "<i> de <n>" is announced on every card.
        .onChange(of: session.position, initial: true) { _, _ in
            speech.stop()
            announceProgress()
        }
        .onChange(of: session.phase) { _, phase in
            if phase == .finished { speech.stop() }
        }
        .onDisappear { speech.stop() }
    }

    // MARK: Toolbar

    /// Cards done so far, the one on screen included (j1-b: 7 filled dots at "7 de 12").
    private var shown: Int {
        session.phase == .finished ? session.total : min(session.total, session.position + 1)
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if #available(macOS 26.0, *) {
            ToolbarItem(placement: .primaryAction) { progress }
                .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .primaryAction) { progress }
        }
        ToolbarItem(placement: .primaryAction) {
            Button(action: flow.exit) {
                Label(String(localized: "Sair do foco"), systemImage: "rectangle.portrait.and.arrow.right")
                    .labelStyle(.titleAndIcon)
            }
            .help(String(localized: "Sair do foco"))
        }
    }

    /// `.dots` and "7 de 12".
    private var progress: some View {
        HStack(spacing: 6) {
            if session.total <= Self.maxDots {
                HStack(spacing: 5) {
                    ForEach(0..<session.total, id: \.self) { index in
                        Circle()
                            .fill(index < shown ? Color.accentColor : Color.primary.opacity(0.1))
                            .frame(width: 7, height: 7)
                    }
                }
                .accessibilityHidden(true)
            }
            Text(ReviewFormatting.progress(shown, of: session.total))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .fixedSize()
    }

    /// More dots than this would not fit the toolbar of the smallest window (760 pt); only "<i> de <n>" shows.
    private static let maxDots = 30

    private func announceProgress() {
        guard session.phase != .finished else { return }
        AccessibilityNotification.Announcement(ReviewFormatting.progress(shown, of: session.total)).post()
    }

    // MARK: Front context

    /// Criterion 10 (AD-122): the context the front shows, from the word's contexts and its answers.
    private func frontContext(of word: VocabularyWord) -> VocabularyContext? {
        let dates = vocabulary.reviewLogs(studyLanguageID: session.studyLanguageID)
            .filter { $0.wordID == word.id }
            .map(\.reviewedAt)
        let id = ReviewFront.context(
            contexts: word.contexts.map { ReviewFront.Context(id: $0.id, savedAt: $0.createdAt) },
            reviewDates: dates
        )
        return word.contexts.first { $0.id == id } ?? word.contexts.first
    }
}

// MARK: - Card

/// The card on screen: its front (`j1-b`, `j1-b-captura`) or its back with the answers (`j1-b-verso`).
private struct ReviewCardView: View {
    let session: ReviewSession
    let word: VocabularyWord
    let context: VocabularyContext?
    let pair: LanguagePair
    let vocabulary: Vocabulary
    let speech: SpeechController
    let voiceLanguage: String?
    /// `ReviewFlow.answer`: ends the session when the day moved.
    let answer: (ReviewRating, Int) -> Void

    /// The position this view shows; answers carry it (criterion 15).
    private var position: Int { session.position }
    private var isNew: Bool { word.review == nil }

    var body: some View {
        ReviewCenteredScroll {
            Group {
                if session.phase == .back {
                    back
                } else {
                    front
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 24)
        }
    }

    // MARK: Front (criterion 5)

    private var front: some View {
        VStack(spacing: 28) {
            VStack(spacing: isNew ? 18 : 22) {
                if isNew {
                    // `.tag.accent` (j1-b-captura).
                    Text(String(localized: "Palavra nova"))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 6)
                        .frame(height: 18)
                        .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 4))
                    if let context, context.origin == .capture {
                        ReviewCaptureImage(contextID: context.id, vocabulary: vocabulary)
                    }
                }
                sentence(size: isNew ? 26 : 30)
                if let context {
                    HStack(spacing: 6) {
                        if context.origin == .capture {
                            Image(systemName: "camera")
                                .accessibilityHidden(true)
                        }
                        Text(ReviewFormatting.originAndDate(context))
                    }
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(EdgeInsets(top: isNew ? 34 : 54, leading: 56, bottom: isNew ? 30 : 44, trailing: 56))
            .frame(maxWidth: Self.cardWidth)
            .background(Color.reviewCard, in: RoundedRectangle(cornerRadius: 16))
            .shadow(color: .black.opacity(0.08), radius: 5, y: 2)
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color(nsColor: .separatorColor).opacity(0.5)))

            Button(action: session.reveal) {
                HStack(spacing: 8) {
                    Text(String(localized: "Mostrar resposta"))
                    Text(String(localized: "Espaço"))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.85))
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 6)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            Text(String(localized: "Depois de revelar: 1 Errei · 2 Difícil · 3 Bom · 4 Fácil"))
                .font(.system(size: 12))
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
        }
    }

    /// The sentence with the form marked (both parts when split, criterion 5); the lemma when the
    /// word has no context left.
    private func sentence(size: CGFloat) -> some View {
        Group {
            if let context {
                Text(ReviewFormatting.sentence(context))
            } else {
                Text(word.lemma)
            }
        }
        .font(.system(size: size, design: .serif))
        .lineSpacing(size * 0.2)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .textSelection(.enabled)
    }

    // MARK: Back (criteria 11–13, 16)

    private var back: some View {
        VStack(spacing: 18) {
            VStack(spacing: 14) {
                sentence(size: 21)
                Divider()
                ReviewBackHeader(word: word, pair: pair)
                speechButtons
                HStack(alignment: .top, spacing: 28) {
                    column(String(localized: "Significado"), word.translation, secondary: false)
                    if let translation = context?.sentenceTranslation, !translation.isEmpty {
                        column(String(localized: "Tradução da frase"), translation, secondary: true)
                    }
                }
            }
            .padding(EdgeInsets(top: 28, leading: 40, bottom: 26, trailing: 40))
            .frame(maxWidth: Self.cardWidth)
            .background(Color.reviewCard, in: RoundedRectangle(cornerRadius: 16))
            .shadow(color: .black.opacity(0.08), radius: 5, y: 2)
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color(nsColor: .separatorColor).opacity(0.5)))

            HStack(spacing: 10) {
                ForEach(ReviewRating.allCases, id: \.self) { rating in
                    answerButton(rating)
                }
            }
            .frame(maxWidth: Self.cardWidth)
            .disabled(session.isSaving)

            if session.saveFailed {
                // Criterion 16: the back stays and the buttons stay active to try again.
                ReviewWarningLine(String(localized: "Não foi possível salvar a resposta. Tente de novo."))
            }
        }
    }

    private func column(_ title: String, _ text: String, secondary: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            // `.sec-t`.
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.tertiary)
                .accessibilityAddTraits(.isHeader)
            Text(text)
                .font(.system(size: 12.5))
                .foregroundStyle(secondary ? .secondary : .primary)
                .lineSpacing(3)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "Ouvir" and "Lento" speak the lemma, as in the J2 detail; hidden without a voice.
    @ViewBuilder
    private var speechButtons: some View {
        if let voiceLanguage {
            let request = SpeechRequest(text: word.lemma, voiceLanguage: voiceLanguage)
            HStack(spacing: 6) {
                Button {
                    speech.toggle(request, for: .cardListen)
                } label: {
                    Label(String(localized: "Ouvir"), systemImage: "speaker.wave.2")
                        .padding(.horizontal, 3)
                }
                Button {
                    speech.toggleSlow(request, for: .cardSlow)
                } label: {
                    Label(String(localized: "Lento"), systemImage: "tortoise")
                        .padding(.horizontal, 3)
                }
            }
            .fixedSize()
        }
    }

    /// `.focus-rate .rb`: the answer, then "<intervalo> · <tecla>" (criteria 11, 12, 61).
    private func answerButton(_ rating: ReviewRating) -> some View {
        let interval = session.preview(rating).map { ReviewIntervalFormat.string(from: Date(), to: $0.due) } ?? ""
        let name = ReviewFormatting.name(of: rating)
        return Button {
            answer(rating, position)
        } label: {
            VStack(spacing: 2) {
                Text(name)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(rating == .again ? Color(nsColor: .systemRed) : .primary)
                Text(verbatim: "\(interval) · \(rating.rawValue)")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }
            .frame(maxWidth: .infinity, minHeight: 54)
            .contentShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(ReviewAnswerButtonStyle(isHighlighted: rating == .good))
        .accessibilityLabel(Text(verbatim: "\(name), \(interval)"))
    }

    /// `.focus-card` and `.focus-rate`: 640 pt.
    static let cardWidth: CGFloat = 640
}

/// The lemma in New York, the class tag and the dictionary's pronunciation (criterion 11; 2b
/// criterion 8: it disappears without one).
private struct ReviewBackHeader: View {
    let word: VocabularyWord
    let pair: LanguagePair

    @State private var pronunciation: String?

    var body: some View {
        VStack(spacing: 8) {
            Text(word.lemma)
                .font(.system(size: 30, weight: .semibold, design: .serif))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .accessibilityAddTraits(.isHeader)
            if word.wordClass != nil || pronunciation != nil {
                HStack(spacing: 8) {
                    if let wordClass = word.wordClass {
                        Text(VocabularyFormatting.name(of: wordClass))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .frame(height: 18)
                            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 4))
                    }
                    if let pronunciation {
                        Text(verbatim: pronunciation)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
            }
        }
        .task(id: word.lemma) {
            let lemma = word.lemma
            let language = pair.study
            pronunciation = await Task.detached(priority: .userInitiated) {
                DictionaryPronunciation.pronunciation(of: lemma, language: language)
            }.value
        }
    }
}

/// `.focus-rate .rb`: white, 10 pt corners, the control shadow; "Bom" with the accent ring.
private struct ReviewAnswerButtonStyle: ButtonStyle {
    let isHighlighted: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(configuration.isPressed ? Color.primary.opacity(0.08) : Color.reviewCard)
                    .shadow(color: .black.opacity(0.22), radius: 0.75, y: 0.5)
            )
            .overlay {
                if isHighlighted {
                    RoundedRectangle(cornerRadius: 10).strokeBorder(Color.accentColor, lineWidth: 2)
                }
            }
    }
}

/// `.shot` of `j1-b-captura`: the capture of the context, above the sentence of a new word.
private struct ReviewCaptureImage: View {
    let contextID: UUID
    let vocabulary: Vocabulary

    @State private var image: NSImage?

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: 420, maxHeight: 150)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(nsColor: .separatorColor)))
                    .accessibilityHidden(true)
            } else {
                // Something on screen so `.task` runs (see `ContextThumbnail`).
                Color.clear
                    .frame(width: 0, height: 0)
                    .accessibilityHidden(true)
            }
        }
        .task(id: contextID) {
            guard let data = vocabulary.imageData(occurrenceID: contextID) else {
                image = nil
                return
            }
            image = await Task.detached(priority: .userInitiated) { NSImage(data: data) }.value
        }
    }
}

// MARK: - End (criterion 17)

/// `j1-b-fim`: the check, "<n> cards revisados", the count of each answer, the line with the
/// accuracy, the minutes and tomorrow, "Revisar os <e> que errei" (only with e > 0) and "Concluir" (↩).
private struct ReviewSummaryCard: View {
    let flow: ReviewFlow
    let summary: ReviewSessionSummary

    var body: some View {
        ReviewCenteredScroll {
            VStack(spacing: 18) {
                ReviewCheckmark()
                Text(ReviewFormatting.reviewed(summary.reviewedCount))
                    .font(.system(size: 30, weight: .semibold, design: .serif))
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                HStack(spacing: 10) {
                    ForEach(ReviewRating.allCases, id: \.self) { rating in
                        VStack(spacing: 2) {
                            Text(verbatim: "\(summary.count(of: rating))")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(.primary)
                            Text(ReviewFormatting.name(of: rating))
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                        .frame(width: 92)
                        .padding(.vertical, 10)
                        .background(Color.reviewContent, in: RoundedRectangle(cornerRadius: 8))
                        .accessibilityElement(children: .combine)
                    }
                }
                Text(ReviewFormatting.summaryLine(summary))
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                HStack(spacing: 10) {
                    if !summary.missedWordIDs.isEmpty {
                        Button(ReviewFormatting.reviewMissed(summary.missedWordIDs.count), action: flow.startMissed)
                            .controlSize(.large)
                            .disabled(!flow.canSave)
                    }
                    Button(action: flow.exit) {
                        HStack(spacing: 8) {
                            Text(String(localized: "Concluir"))
                            Text(verbatim: "↩")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.white.opacity(0.85))
                                .accessibilityHidden(true)
                        }
                        .padding(.horizontal, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }
                .padding(.top, 4)
            }
            .frame(maxWidth: .infinity)
            .padding(EdgeInsets(top: 54, leading: 56, bottom: 44, trailing: 56))
            .frame(maxWidth: ReviewCardView.cardWidth)
            .background(Color.reviewCard, in: RoundedRectangle(cornerRadius: 16))
            .shadow(color: .black.opacity(0.08), radius: 5, y: 2)
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color(nsColor: .separatorColor).opacity(0.5)))
            .padding(24)
        }
    }
}
