import SwiftUI

/// The settings form of `.doan/assets/macos.css` (`.form`, `.form-sec`, `.form-box`, `.form-row`,
/// `.form-foot`), shared by the A3 and A5 tabs.
enum SettingsForm {
    /// `.set-a`: the settings window is 560 pt wide.
    static let width: CGFloat = 560
    /// `.form`: 20 pt top and bottom, 24 pt left and right, 18 pt between blocks.
    static let padding = EdgeInsets(top: 20, leading: 24, bottom: 20, trailing: 24)
    static let blockSpacing: CGFloat = 18
}

/// `.form-sec`: a heading, a rounded box of rows and an optional footer.
struct SettingsSection<Content: View>: View {
    let title: String
    let footer: String?
    @ViewBuilder let content: Content

    init(_ title: String, footer: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.footer = footer
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .padding(.leading, 10)
                .padding(.bottom, 6)
                .accessibilityAddTraits(.isHeader)
            SettingsBox { content }
            if let footer {
                Text(footer)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.tertiary)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 10)
                    .padding(.top, 6)
            }
        }
    }
}

/// `.form-box`: control background, 10 pt corners, a 1 pt inner separator line. Rows are separated
/// by `SettingsRowDivider`.
struct SettingsBox<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) { content }
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(nsColor: .separatorColor).opacity(0.5)))
    }
}

/// `.form-row + .form-row { border-top }`.
struct SettingsRowDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color(nsColor: .separatorColor).opacity(0.5))
            .frame(height: 1)
    }
}

/// `.form-row .lbl` with its `.sub`: a 13 pt title and an 11.5 pt description.
struct SettingsRowLabel: View {
    let title: String
    let description: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 13))
            Text(description)
                .font(.system(size: 11.5))
                .foregroundStyle(.tertiary)
                .lineSpacing(1.5)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension View {
    /// `.form-row`: 9 pt by 12 pt padding, 12 pt between the parts.
    func settingsRowPadding() -> some View {
        padding(.vertical, 9).padding(.horizontal, 12)
    }
}
