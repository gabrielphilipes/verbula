import AppKit
import Capabilities
import Lexicon
import Study
import SwiftUI
import Translate

/// Detail of a record (criterion 28): direction tag, origin and date, "Original" and "Tradução".
/// Each section header carries its own copy and listen buttons (listen hidden when no voice speaks
/// that block's language). Since phase 2a the words of the block in the study language open P2, with
/// P1's dotted and purple saved underlines in that block only (2a criterion 36, AD-064).
struct HistoryDetailView: View {
    let entry: HistoryEntry
    let pair: LanguagePair
    let speaker: HistorySpeaker
    let words: HistoryWords
    /// Block whose "Copiar" shows "Copiado" for a moment after a click.
    @State private var copiedKey: String?

    var body: some View {
        let direction = entry.direction
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    Text(LanguageNames.direction(direction))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 4))
                    Text(HistoryFormatting.originAndDate(entry, now: Date(), calendar: .current))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .padding(.bottom, 28)

                sectionHeader(
                    String(localized: "Original"),
                    text: entry.sourceText,
                    language: direction.source,
                    copyLabel: String(localized: "Copiar original"),
                    listenLabel: String(localized: "Ouvir original"),
                    key: "original"
                )
                block(.source, text: entry.sourceText, size: 20, color: .labelColor, language: direction.source)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 14)
                    .padding(.bottom, 20)

                Divider()
                    .padding(.bottom, 20)

                sectionHeader(
                    String(localized: "Tradução"),
                    text: entry.translatedText,
                    language: direction.target,
                    copyLabel: String(localized: "Copiar tradução"),
                    listenLabel: String(localized: "Ouvir tradução"),
                    key: "translation"
                )
                block(.target, text: entry.translatedText, size: 18, color: .secondaryLabelColor, language: direction.target)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 14)
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 26)
        }
    }

    // MARK: Clickable words (phase 2a)

    /// The block in the study language has clickable words; the other stays plain text.
    @ViewBuilder
    private func block(_ side: TextSide, text: String, size: CGFloat, color: NSColor, language: Locale.Language) -> some View {
        if WordTarget.clickableSide(of: entry.direction, study: pair.study) == side,
           let studyLanguageID = words.activeStudyLanguageID {
            let targets = words.targets(in: text, language: pair.study)
            WordParagraph(
                text: text,
                font: .systemFont(ofSize: size),
                color: color,
                lineSpacing: SelectableText.lineSpacing,
                marks: WordMarks(
                    targets: targets,
                    saved: SavedWordMarks.ranges(
                        of: targets,
                        savedKeys: words.vocabulary.savedKeys(studyLanguageID: studyLanguageID)
                    ),
                    active: words.cards.activeRanges(in: side.historyAnchor)
                ),
                accessibilityLabel: String(localized: "Texto em \(LanguageNames.lowercased(language))"),
                onWordClick: { target, rect, view in
                    words.open(target, side: side, of: entry, pair: pair, rect: rect, in: view)
                }
            )
        } else {
            SelectableText(text, size: size, color: color)
        }
    }

    private func sectionHeader(
        _ title: String,
        text: String,
        language: Locale.Language,
        copyLabel: String,
        listenLabel: String,
        key: String
    ) -> some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            let copyKey = "\(entry.id)-\(key)"
            headerButton(
                title: copiedKey == copyKey ? String(localized: "Copiado") : String(localized: "Copiar"),
                accessibility: copiedKey == copyKey ? String(localized: "Copiado") : copyLabel,
                help: copyLabel
            ) {
                let pasteboard = NSPasteboard.general
                pasteboard.clearContents()
                pasteboard.setString(text, forType: .string)
                copiedKey = copyKey
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(1.5))
                    if copiedKey == copyKey { copiedKey = nil }
                }
            } icon: {
                PanelIcon(symbol: .copy, size: 13)
            }
            if speaker.canSpeak(language) {
                let speaking = speaker.isSpeaking(copyKey)
                headerButton(
                    title: speaking ? String(localized: "Parar") : String(localized: "Ouvir"),
                    accessibility: speaking ? String(localized: "Parar") : listenLabel,
                    help: listenLabel
                ) {
                    speaker.toggle(text, language: language, key: copyKey)
                } icon: {
                    Image(systemName: speaking ? "stop.fill" : "speaker.wave.2")
                        .font(.system(size: 11))
                        .frame(width: 13)
                }
            }
        }
        .frame(height: 14)
    }

    /// Small labelled button of a section header: icon and a short text that gives feedback
    /// ("Copiar" → "Copiado", "Ouvir" → "Parar").
    private func headerButton(
        title: String,
        accessibility: String,
        help: String,
        action: @escaping () -> Void,
        @ViewBuilder icon: () -> some View
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                icon()
                Text(title)
                    .font(.system(size: 11.5))
            }
            .foregroundStyle(.secondary)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(accessibility)
    }
}

/// Selectable paragraph that fills each line before wrapping, as the canvas does. SwiftUI `Text`
/// uses the system's standard line-break strategy, which pushes a word down to avoid a one-word
/// last line, so "Precisamos descobrir por que o build continua falhando." wrapped after "build"
/// with the column half empty.
///
/// A read-only `NSTextView`, not a selectable `NSTextField`: clicking a selectable field hands the
/// text to the window's field editor, which redraws it with the field's own `font`/`textColor`
/// (13 pt, label colour) and drops the attributed size, colour and line spacing. A text view
/// draws its own storage, so selecting, ⌘C and window activation leave the attributes alone.
struct SelectableText: NSViewRepresentable {
    let text: String
    let size: CGFloat
    let color: NSColor

    /// Shared with the clickable block (`WordParagraph`), so both blocks have the same pitch.
    static let lineSpacing: CGFloat = 6

    init(_ text: String, size: CGFloat, color: NSColor) {
        self.text = text
        self.size = size
        self.color = color
    }

    func makeNSView(context: Context) -> NSTextView {
        // TextKit 1, so `sizeThatFits` can measure with the view's own layout manager.
        let view = NSTextView(usingTextLayoutManager: false)
        view.isEditable = false
        view.isSelectable = true
        view.isRichText = false
        view.importsGraphics = false
        view.drawsBackground = false
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        view.textContainer?.widthTracksTextView = true
        view.isVerticallyResizable = false
        view.isHorizontallyResizable = false
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return view
    }

    func updateNSView(_ view: NSTextView, context: Context) {
        apply(to: view)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView view: NSTextView, context: Context) -> CGSize? {
        guard let layoutManager = view.layoutManager, let container = view.textContainer else { return nil }
        apply(to: view)
        let width = proposal.width ?? NSAttributedString(string: text, attributes: attributes).size().width
        let previous = container.size
        container.size = NSSize(width: width, height: .greatestFiniteMagnitude)
        layoutManager.ensureLayout(for: container)
        let height = layoutManager.usedRect(for: container).height
        container.size = previous
        return CGSize(width: width, height: ceil(height))
    }

    /// Replaces the storage only when the content or its style changed, so a SwiftUI update does
    /// not drop the user's selection.
    private func apply(to view: NSTextView) {
        let attributes = self.attributes
        view.typingAttributes = attributes
        guard let storage = view.textStorage else { return }
        let current = storage.length > 0 ? storage.attributes(at: 0, effectiveRange: nil) : [:]
        let unchanged = storage.string == text
            && current[.font] as? NSFont == attributes[.font] as? NSFont
            && current[.foregroundColor] as? NSColor == color
        guard !unchanged else { return }
        storage.setAttributedString(NSAttributedString(string: text, attributes: attributes))
    }

    private var attributes: [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = Self.lineSpacing
        paragraph.lineBreakStrategy = []
        return [
            .font: NSFont.systemFont(ofSize: size),
            .foregroundColor: color,
            .paragraphStyle: paragraph,
        ]
    }
}
