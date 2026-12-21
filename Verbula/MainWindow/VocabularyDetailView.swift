import AppKit
import Capabilities
import Lexicon
import Study
import SwiftUI
import Translate

/// The detail of a word in the J2 (`j2-b`, 2b criteria 6-10, 14; 3a criterion 24): the lemma in New
/// York, the class tag, the dictionary's pronunciation and the review status ("Aprendendo · próxima
/// em 2 dias", computed with the review clock's `day`), the
/// translation with "Ouvir" and "Lento", "Dicionário" and "Explicação", and the contexts from the
/// newest. A section without data disappears without a message (criterion 7). The detail scrolls on
/// its own and wraps its text (criterion 14).
struct VocabularyDetailView: View {
    let word: VocabularyWord
    /// The review clock's day (3a criteria 22, 24): the status and "próxima em…" are read with it.
    let day: ReviewDay
    let pair: LanguagePair
    let vocabulary: Vocabulary
    let speech: SpeechController
    /// The study language's voice; `nil` hides "Ouvir" and "Lento".
    let voiceLanguage: String?

    /// 2b criterion 8: read from the system dictionary off the main thread; `nil` hides it.
    @State private var pronunciation: String?

    var body: some View {
        ScrollView {
            // `.detail` of the canvas: 26/32 pt padding, 16 pt between blocks.
            VStack(alignment: .leading, spacing: 16) {
                header
                translationLine
                sections
                Divider()
                    .padding(.vertical, 4)
                occurrences
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 26)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .task(id: word.lemma) {
            let lemma = word.lemma
            let language = pair.study
            pronunciation = await Task.detached(priority: .userInitiated) {
                DictionaryPronunciation.pronunciation(of: lemma, language: language)
            }.value
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(word.lemma)
                .font(.system(size: 34, weight: .semibold, design: .serif))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            // 3a criterion 24: the status is always there, so the line always shows.
            HStack(spacing: 8) {
                if let wordClass = word.wordClass {
                    // `.tag` of the canvas.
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
                reviewStatus
            }
        }
    }

    /// "<dot> Aprendendo · próxima em 2 dias" (`j2-b`): 12 pt, secondary, the 8 pt dot 5 pt before.
    private var reviewStatus: some View {
        let status = ReviewStatus.of(word.review, day: day)
        return HStack(spacing: 5) {
            Circle()
                .fill(VocabularyFormatting.color(of: status))
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            Text(ReviewStatus.detail(word.review, day: day))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .fixedSize()
    }

    /// The translation, then "Ouvir" and "Lento" (2b criterion 9), which speak the lemma like P2's;
    /// the buttons go under the translation when both do not fit on one line (criterion 14).
    private var translationLine: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 16) {
                translation.fixedSize()
                speechButtons
            }
            VStack(alignment: .leading, spacing: 10) {
                translation
                speechButtons
            }
        }
    }

    private var translation: some View {
        Text(word.translation)
            .font(.system(size: 16))
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
    }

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

    // MARK: Dicionário and Explicação

    @ViewBuilder
    private var sections: some View {
        let definition = word.shownDefinition
        let explanation = word.shownExplanation
        if definition != nil || explanation != nil {
            SectionColumns {
                if let definition {
                    VStack(alignment: .leading, spacing: 4) {
                        sectionTitle(String(localized: "Dicionário"))
                        Text(definition)
                            .font(.system(size: 12.5))
                            .lineSpacing(3)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if let explanation {
                    VStack(alignment: .leading, spacing: 4) {
                        // Model text always carries the badge (2a Must never "Conteúdo gerado sem selo").
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            sectionTitle(String(localized: "Explicação"))
                            GeneratedBadge()
                        }
                        ExplanationParagraphs(markdown: explanation)
                    }
                }
            }
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        // `.sec-t` of the canvas.
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.tertiary)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: Ocorrências

    private var occurrences: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle(VocabularyFormatting.occurrences(word.contexts.count))
            VStack(alignment: .leading, spacing: 14) {
                ForEach(word.contexts) { context in
                    OccurrenceRow(context: context, vocabulary: vocabulary)
                }
            }
            // `.timeline::before`: the line through the dots.
            .background(alignment: .leading) {
                Rectangle()
                    .fill(Color(nsColor: .separatorColor))
                    .frame(width: 1.5)
                    .padding(.vertical, 6)
                    .padding(.leading, 3.75)
            }
        }
    }
}

/// One context of the timeline (`.tl-item`): date and origin, the sentence with the form marked,
/// its translation and, when it came from a capture, the thumbnail (criteria 6, 10).
private struct OccurrenceRow: View {
    let context: VocabularyContext
    let vocabulary: Vocabulary

    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            Circle()
                .fill(Color(nsColor: .textBackgroundColor))
                .overlay(Circle().strokeBorder(Color.accentColor, lineWidth: 2))
                .frame(width: 9, height: 9)
                .padding(.top, 4)
                .accessibilityHidden(true)
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(VocabularyFormatting.dateAndOrigin(context))
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                    Text(VocabularyFormatting.sentence(context))
                        .font(.system(size: 13.5))
                        .lineSpacing(3)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(context.sentenceTranslation)
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                ContextThumbnail(contextID: context.id, vocabulary: vocabulary)
            }
        }
    }
}

/// `.thumb`: the capture of a context reduced in memory, or nothing when it has none (criteria 6,
/// 10). Must never "Imagem órfã": no copy is written. Also used by the edit (`j2-editar`).
struct ContextThumbnail: View {
    let contextID: UUID
    let vocabulary: Vocabulary
    @State private var thumbnail: NSImage?

    var body: some View {
        Group {
            if let thumbnail {
                // No action: the frame draws none (criterion 10).
                Image(nsImage: thumbnail)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 64, height: 42)
                    .clipShape(RoundedRectangle(cornerRadius: 5))
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color(nsColor: .separatorColor)))
                    .accessibilityHidden(true)
            } else {
                // Something on screen while there is no image, so `.task` runs and loads it (2b
                // review F1): an empty `Group` is never shown and its task never starts.
                Color.clear
                    .frame(width: 0, height: 0)
                    .accessibilityHidden(true)
            }
        }
        .task(id: contextID) {
            guard let data = vocabulary.imageData(occurrenceID: contextID) else {
                thumbnail = nil
                return
            }
            thumbnail = await Task.detached(priority: .utility) { Self.thumbnail(from: data) }.value
        }
    }

    /// The image scaled down to about twice the thumbnail's size, so only that stays in memory.
    private nonisolated static func thumbnail(from data: Data) -> NSImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceThumbnailMaxPixelSize: 160,
              ] as CFDictionary)
        else { return nil }
        return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
    }
}

/// The stored explanation (Markdown of `ExplanationText`): paragraphs with inline emphasis, and the
/// examples as an italic list, as in P2.
private struct ExplanationParagraphs: View {
    let markdown: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(ExplanationText.blocks(of: markdown).enumerated()), id: \.offset) { _, block in
                switch block {
                case .paragraph(let text):
                    Text(Self.inline(text))
                case .example(let text):
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(verbatim: "•")
                            .accessibilityHidden(true)
                        Text(Self.inline(text)).italic().foregroundStyle(.secondary)
                    }
                    .padding(.leading, 4)
                }
            }
        }
        .font(.system(size: 12.5))
        .lineSpacing(3)
        .textSelection(.enabled)
        .fixedSize(horizontal: false, vertical: true)
    }

    private static func inline(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
    }
}

/// "Dicionário" and "Explicação" side by side (`flex: 1` and `flex: 1.3`, 28 pt apart) when the
/// detail is wide enough, one under the other when it is narrow or only one exists (criterion 14).
private struct SectionColumns: Layout {
    private static let spacing: CGFloat = 28
    private static let stackSpacing: CGFloat = 16
    private static let minimumSideBySide: CGFloat = 380

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 600
        if let widths = columnWidths(width, count: subviews.count) {
            let height = zip(subviews, widths)
                .map { $0.sizeThatFits(ProposedViewSize(width: $1, height: nil)).height }
                .max() ?? 0
            return CGSize(width: width, height: height)
        }
        let heights = subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }
        return CGSize(width: width, height: heights.reduce(0, +) + Self.stackSpacing * CGFloat(max(0, heights.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        if let widths = columnWidths(bounds.width, count: subviews.count) {
            var x = bounds.minX
            for (subview, width) in zip(subviews, widths) {
                subview.place(at: CGPoint(x: x, y: bounds.minY), proposal: ProposedViewSize(width: width, height: nil))
                x += width + Self.spacing
            }
            return
        }
        var y = bounds.minY
        for subview in subviews {
            let proposal = ProposedViewSize(width: bounds.width, height: nil)
            subview.place(at: CGPoint(x: bounds.minX, y: y), proposal: proposal)
            y += subview.sizeThatFits(proposal).height + Self.stackSpacing
        }
    }

    /// The two column widths in the canvas's 1 : 1.3 ratio, or `nil` to stack.
    private func columnWidths(_ width: CGFloat, count: Int) -> [CGFloat]? {
        guard count == 2, width >= Self.minimumSideBySide else { return nil }
        let available = width - Self.spacing
        let first = available / 2.3
        return [first, available - first]
    }
}
