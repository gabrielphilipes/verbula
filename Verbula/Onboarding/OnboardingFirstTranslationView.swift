import AppKit
import Capabilities
import Lexicon
import Observation
import os
import Study
import SwiftUI
import Translate

/// State of O6 (criteria 47-52): the study language's ready sentence (`FirstTranslation`), its
/// translation to the native done live, the compact card of the clicked word and "Salvar e concluir".
/// One model per visit to O6; `close()` drops the card and everything in flight.
@MainActor @Observable
final class FirstTranslationModel {
    let first: FirstTranslation
    let pair: LanguagePair
    /// The `StudyLanguage` chosen in O2: the only place "Salvar e concluir" writes (criterion 49).
    let studyLanguageID: UUID
    /// The clickable words of the sentence, with the P2 rules (criterion 48).
    let targets: [WordTarget]
    /// The sentence translated to the native (criterion 47); `nil` while it is on its way.
    private(set) var sentenceTranslation: String?
    /// Common Loading state: the placeholder line shows only after 300 ms.
    private(set) var showsIndicator = false
    /// The compact card that is open, if any.
    private(set) var card: WordCardModel?
    /// The word whose card is open (highlighted).
    private(set) var activeRanges: [NSRange] = []

    /// Translator of the sentence and of the card; its session lives in the O6 view (AD-009).
    @ObservationIgnored let provider = AppleTranslationProvider()
    @ObservationIgnored let speech: SpeechController
    @ObservationIgnored private let vocabulary: Vocabulary
    @ObservationIgnored private let jobs: ExplanationJobs
    @ObservationIgnored private let voiceLanguage: String?
    /// The word was saved: the onboarding ends (criteria 49, 51).
    @ObservationIgnored private let onSaved: @MainActor () -> Void
    @ObservationIgnored private var popover: NSPopover?
    @ObservationIgnored private lazy var popoverDelegate = FirstTranslationPopoverDelegate { [weak self] closed in
        guard let self, closed === self.popover else { return }
        self.tearDownCard()
    }
    @ObservationIgnored private static let logger = Logger(subsystem: "io.github.gabrielphilipes.verbula", category: "onboarding")

    init(
        first: FirstTranslation,
        pair: LanguagePair,
        studyLanguageID: UUID,
        vocabulary: Vocabulary,
        speech: SpeechController,
        capabilities: LanguageCapabilities,
        onSaved: @escaping @MainActor () -> Void
    ) {
        self.first = first
        self.pair = pair
        self.studyLanguageID = studyLanguageID
        self.vocabulary = vocabulary
        self.jobs = ExplanationJobs(vocabulary: vocabulary)
        self.speech = speech
        self.voiceLanguage = capabilities.voiceLanguage(for: pair.study)
        self.onSaved = onSaved
        self.targets = WordTarget.all(in: first.sentence, language: pair.study)
    }

    /// The highlighted word as a target of the sentence.
    var highlighted: WordTarget? {
        WordTarget.at(first.wordRange.location, in: targets)
    }

    /// Criterion 52: the highlighted word is saved with this sentence already. Read again after
    /// every save (`Vocabulary.revision`).
    var contextSaved: Bool {
        _ = vocabulary.revision
        guard let highlighted else { return false }
        return vocabulary.word(key: highlighted.key, studyLanguageID: studyLanguageID)?.hasContext(first.sentence) ?? false
    }

    /// Criterion 47: the sentence to the native, by the system translator.
    func translateSentence() async {
        guard sentenceTranslation == nil else { return }
        let indicator = Task { [weak self] in
            try? await Task.sleep(for: WordCardModel.indicatorDelay)
            guard !Task.isCancelled else { return }
            self?.showsIndicator = true
        }
        defer { indicator.cancel() }
        do {
            let translated = try await provider.translate(first.sentence, direction: pair.fromStudy)
            sentenceTranslation = translated.trimmingCharacters(in: .whitespacesAndNewlines)
        } catch {
            if !(error is CancellationError) { Self.logger.error("O6 sentence translation failed: \(String(describing: error), privacy: .public)") }
        }
    }

    /// Criterion 48: the compact card of `target`, anchored on `rect` of `view`.
    func open(_ target: WordTarget, rect: NSRect, of view: NSView) {
        close()
        guard let lookup = WordLookup(
            target: target,
            in: first.sentence,
            pair: pair,
            studyLanguageID: studyLanguageID,
            // Criterion 49 (Q13): saved as "Digitado".
            source: .typed,
            date: Date()
        ) else { return }
        // No explanation and no "nesta frase" in O6 (frame note): the model is never asked.
        let card = WordCardModel(lookup: lookup, vocabulary: vocabulary, jobs: jobs, voiceLanguage: voiceLanguage, explains: false)
        let popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = popoverDelegate
        let hosting = NSHostingController(rootView: FirstTranslationCard(model: self, card: card))
        hosting.sizingOptions = [.preferredContentSize]
        popover.contentViewController = hosting
        self.card = card
        self.popover = popover
        activeRanges = target.ranges
        popover.show(relativeTo: rect, of: view, preferredEdge: .minY)
        card.start(translator: provider)
    }

    /// "Salvar e concluir" (criterion 49): through `Vocabulary.save`, then the onboarding ends only
    /// when the save came back without error. A failure keeps the card with AD-065's line.
    func saveAndConclude() {
        guard let card else { return }
        card.save()
        guard card.saved != nil, !card.saveFailed, contextSaved else { return }
        close()
        onSaved()
    }

    /// Esc, a click outside, "Voltar", "Pular" or the window closing: nothing unsaved is kept.
    func close() {
        guard let popover else { return }
        tearDownCard()
        popover.close()
    }

    /// Leaving O6 for good.
    func stop() {
        close()
        provider.cancelPending()
    }

    private func tearDownCard() {
        card?.cancel()
        if speech.speaking == .cardListen || speech.speaking == .cardSlow { speech.stop() }
        card = nil
        popover = nil
        activeRanges = []
    }
}

private final class FirstTranslationPopoverDelegate: NSObject, NSPopoverDelegate {
    let onClose: @MainActor (NSPopover) -> Void

    init(onClose: @escaping @MainActor (NSPopover) -> Void) {
        self.onClose = onClose
    }

    func popoverDidClose(_ notification: Notification) {
        guard let popover = notification.object as? NSPopover else { return }
        MainActor.assumeIsolated { onClose(popover) }
    }
}

/// O6 · Sua primeira tradução (canvas frame `o6-a`, `.doan/canvases/1-installation-onboarding.html`;
/// criteria 47-52): the title, the "<estudo> → <nativo>" box with the sentence (every word dotted,
/// the highlighted one with a border) and its live translation, and the line under it. The
/// container draws "Voltar", the 6 dots, "Pular" and "Concluir".
struct OnboardingFirstTranslationView: View {
    let model: FirstTranslationModel

    var body: some View {
        VStack(spacing: 0) {
            OnboardingTitle(String(localized: "Sua primeira tradução"))
                .padding(.top, 70)
                .padding(.bottom, 6)
            OnboardingSubtitle(String(localized: "Clique na palavra destacada para ver o card dela."))
                .padding(.bottom, 20)
            box
            Text(String(localized: "Salve a palavra no card para concluir. Ela será a primeira do seu vocabulário."))
                .font(.system(size: 11.5))
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 500)
                .padding(.top, 14)
            Spacer(minLength: 0)
        }
        .task { await model.translateSentence() }
        .translationTask(model.provider.configuration) { session in
            await model.provider.run(with: session)
        }
        .onDisappear { model.stop() }
    }

    /// The box: the direction, the sentence and, under a line, its translation.
    private var box: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: "\(LanguageNames.capitalized(model.pair.study)) → \(LanguageNames.capitalized(model.pair.native))")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.bottom, 8)
            FirstTranslationSentence(
                text: model.first.sentence,
                highlighted: model.first.wordRange,
                marks: WordMarks(targets: model.targets, active: model.activeRanges),
                onWordClick: { target, rect, view in model.open(target, rect: rect, of: view) }
            )
            Divider()
                .padding(.vertical, 10)
            translation
        }
        .padding(EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16))
        .frame(width: 440, alignment: .leading)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
    }

    @ViewBuilder
    private var translation: some View {
        if let translated = model.sentenceTranslation {
            Text(translated)
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            RoundedRectangle(cornerRadius: 4)
                .fill(Color.primary.opacity(model.showsIndicator ? 0.08 : 0))
                .frame(width: 220, height: 8)
                .frame(height: 18)
                .accessibilityLabel(String(localized: "Traduzindo"))
        }
    }
}

/// The O6 sentence: P2's clickable words (dotted, the open one highlighted) in 17 pt, and the
/// highlighted word in the accent colour with a rounded border (`o6-a`).
private struct FirstTranslationSentence: NSViewRepresentable {
    static let font = NSFont.systemFont(ofSize: 17)

    let text: String
    let highlighted: NSRange
    let marks: WordMarks
    let onWordClick: (WordTarget, NSRect, NSView) -> Void

    func makeNSView(context: Context) -> FirstTranslationTextView {
        let view = FirstTranslationTextView(usingTextLayoutManager: false)
        view.isEditable = false
        view.isSelectable = true
        view.isRichText = false
        view.importsGraphics = false
        view.drawsBackground = false
        // Room for the border around the highlighted word.
        view.textContainerInset = NSSize(width: 4, height: 3)
        view.textContainer?.lineFragmentPadding = 0
        view.textContainer?.widthTracksTextView = true
        view.isVerticallyResizable = false
        view.isHorizontallyResizable = false
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return view
    }

    func updateNSView(_ view: FirstTranslationTextView, context: Context) {
        apply(to: view)
        view.marks = marks
        view.setAccessibilityLabel(text)
        view.onWordClick = { [weak view] target, rect in
            guard let view else { return }
            onWordClick(target, rect, view)
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView view: FirstTranslationTextView, context: Context) -> CGSize? {
        guard let layoutManager = view.layoutManager, let container = view.textContainer else { return nil }
        apply(to: view)
        let inset = view.textContainerInset
        let width = proposal.width ?? (NSAttributedString(string: text, attributes: [.font: Self.font]).size().width + inset.width * 2)
        let previous = container.size
        container.size = NSSize(width: width - inset.width * 2, height: .greatestFiniteMagnitude)
        layoutManager.ensureLayout(for: container)
        let height = layoutManager.usedRect(for: container).height
        container.size = previous
        return CGSize(width: width, height: ceil(height + inset.height * 2))
    }

    private func apply(to view: FirstTranslationTextView) {
        view.highlighted = highlighted
        guard let storage = view.textStorage, storage.string != text else { return }
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 4
        paragraph.lineBreakStrategy = []
        let styled = NSMutableAttributedString(string: text, attributes: [
            .font: Self.font,
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: paragraph,
        ])
        if NSMaxRange(highlighted) <= styled.length {
            styled.addAttribute(.foregroundColor, value: NSColor.controlAccentColor, range: highlighted)
            // Room for the border: the spaces around the word grow, the word itself does not move.
            if highlighted.location > 0 {
                styled.addAttribute(.kern, value: 4, range: NSRange(location: highlighted.location - 1, length: 1))
            }
            if NSMaxRange(highlighted) < styled.length {
                styled.addAttribute(.kern, value: 4, range: NSRange(location: NSMaxRange(highlighted), length: 1))
            }
        }
        storage.setAttributedString(styled)
        view.applyMarks()
    }
}

/// `WordTextView` that draws the accent border of the highlighted word.
final class FirstTranslationTextView: WordTextView {
    var highlighted = NSRange(location: NSNotFound, length: 0) {
        didSet { if highlighted != oldValue { needsDisplay = true } }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard highlighted.location != NSNotFound, NSMaxRange(highlighted) <= (textStorage?.length ?? 0) else { return }
        let box = rect(for: highlighted).insetBy(dx: -3, dy: -1)
        let path = NSBezierPath(roundedRect: box, xRadius: 5, yRadius: 5)
        path.lineWidth = 2
        NSColor.controlAccentColor.setStroke()
        path.stroke()
    }
}

/// The compact card of `o6-a` (criterion 48): lemma and class, translation, "Ouvir" and "Lento", the
/// dictionary's first sense when there is one, and "Salvar e concluir". No generated explanation
/// and no "nesta frase" (frame note). The P2 rules (lemma, class, dictionary, voice) come from
/// `WordCardModel`.
private struct FirstTranslationCard: View {
    let model: FirstTranslationModel
    let card: WordCardModel

    static let width: CGFloat = 318

    var body: some View {
        let shown = card.shownCard
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(shown.title)
                    .font(.system(size: 22, weight: .semibold, design: .serif))
                    .textSelection(.enabled)
                    .accessibilityAddTraits(.isHeader)
                if let partOfSpeech = shown.partOfSpeech {
                    Text(WordCardFormatting.name(of: partOfSpeech))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 4))
                }
            }
            translation(shown.translation)
                .padding(.top, 4)
            if let request = card.speech {
                HStack(spacing: 6) {
                    Button {
                        model.speech.toggle(request, for: .cardListen)
                    } label: {
                        Label(String(localized: "Ouvir"), systemImage: "speaker.wave.2")
                    }
                    Button {
                        model.speech.toggleSlow(request, for: .cardSlow)
                    } label: {
                        Label(String(localized: "Lento"), systemImage: "clock")
                    }
                }
                .padding(.top, 8)
            }
            if let definition = shown.definition {
                Text(definition)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
            }
            // AD-065: why the word cannot be saved, or that the last save failed.
            if let message = card.message {
                Text(message)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
            }
            saveButton
                .padding(.top, 12)
        }
        .padding(14)
        .frame(width: Self.width, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .onExitCommand { model.close() }
    }

    @ViewBuilder
    private func translation(_ translation: String?) -> some View {
        if let translation {
            Text(translation)
                .font(.system(size: 14))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            RoundedRectangle(cornerRadius: 4)
                .fill(Color.primary.opacity(card.showsIndicator ? 0.08 : 0))
                .frame(width: 120, height: 8)
                .frame(height: 17)
                .accessibilityLabel(String(localized: "Traduzindo"))
        }
    }

    /// Criterion 49; criterion 52 (AD-062): a context already saved shows the saved line, disabled.
    @ViewBuilder
    private var saveButton: some View {
        if card.contextAlreadySaved {
            Button {} label: {
                Label(String(localized: "Salva · este contexto já está guardado"), systemImage: "checkmark")
            }
            .buttonStyle(SavedContextButtonStyle())
            .disabled(true)
        } else {
            Button(action: model.saveAndConclude) {
                HStack(spacing: 6) {
                    if card.isWaiting && card.showsIndicator {
                        ProgressView().controlSize(.mini)
                    } else {
                        Image(systemName: "bookmark")
                    }
                    Text(String(localized: "Salvar e concluir"))
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .disabled(!card.canSave)
        }
    }
}

/// `.saved-btn` of P2, full width: the green label on the green tint, dimmed while disabled.
private struct SavedContextButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13))
            .foregroundStyle(Color.savedGreen)
            .frame(maxWidth: .infinity)
            .frame(height: 28)
            .background(Color.savedGreenTint, in: RoundedRectangle(cornerRadius: 6))
            .opacity(isEnabled ? 1 : 0.6)
    }
}
