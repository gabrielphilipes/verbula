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
                Text(entry.sourceText)
                    .font(.system(size: 20))
                    .lineSpacing(6)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 14)
                    .padding(.bottom, 20)

                Divider()
                    .padding(.bottom, 20)

                sectionLabel(String(localized: "Tradução"))
                Text(entry.translatedText)
                    .font(.system(size: 18))
                    .lineSpacing(6)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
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
