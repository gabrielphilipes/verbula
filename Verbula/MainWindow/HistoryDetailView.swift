import AppKit
import SwiftUI
import Translate

/// Detail of a record (criterion 28): direction tag, origin and date, "Original" (plain text,
/// no clickable words, AD-004) and "Tradução".
struct HistoryDetailView: View {
    let entry: HistoryEntry

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    Text(LanguageNames.direction(entry.direction))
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

                sectionLabel(String(localized: "Original"))
                WrappingText(entry.sourceText, size: 20, color: .labelColor)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 14)
                    .padding(.bottom, 20)

                Divider()
                    .padding(.bottom, 20)

                sectionLabel(String(localized: "Tradução"))
                WrappingText(entry.translatedText, size: 18, color: .secondaryLabelColor)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 14)
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 26)
        }
    }

    private func sectionLabel(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundStyle(.secondary)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Selectable paragraph that fills each line before wrapping, as the canvas does. SwiftUI `Text`
/// uses the system's standard line-break strategy, which pushes a word down to avoid a one-word
/// last line, so "Precisamos descobrir por que o build continua falhando." wrapped after "build"
/// with the column half empty.
private struct WrappingText: NSViewRepresentable {
    let text: String
    let size: CGFloat
    let color: NSColor

    init(_ text: String, size: CGFloat, color: NSColor) {
        self.text = text
        self.size = size
        self.color = color
    }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField(wrappingLabelWithString: "")
        field.isSelectable = true
        field.lineBreakStrategy = []
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        field.attributedStringValue = attributed
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView field: NSTextField, context: Context) -> CGSize? {
        let width = proposal.width ?? attributed.size().width
        let height = attributed.boundingRect(
            with: NSSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading]
        ).height
        return CGSize(width: width, height: ceil(height))
    }

    private var attributed: NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 6
        paragraph.lineBreakStrategy = []
        return NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: size),
            .foregroundColor: color,
            .paragraphStyle: paragraph,
        ])
    }
}
