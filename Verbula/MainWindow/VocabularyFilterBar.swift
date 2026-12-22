import Study
import SwiftUI
import Translate

/// The filter strip of J2 (`j2b-chips` of `.doan/canvases/3-main-window.html`, 2b criteria 15-18,
/// 57; 3a criteria 25, 26): the chips "Todas", "Vencem hoje", "Verbos", "Da captura" and the filter
/// button, whose system menu has the groups "Classe", "Origem", "Data" and "Revisão". Chips and menu
/// edit the same `VocabularyFilters`, so they always show the same state; the rule is
/// `VocabularyList.matches`, read at the review clock's `now` (3a criterion 22).
struct VocabularyFilterBar: View {
    @Binding var filters: VocabularyFilters
    /// The "Classe" items: only the classes the active language's words have (criterion 16).
    let classes: [VocabularyClass]

    var body: some View {
        // `.chips` of the canvas: 6 pt apart, wrapping into a second line in the 300 pt column.
        ChipFlowLayout(spacing: 6) {
            // "Todas" only clears the filters; the search stays (criterion 17).
            FilterChip(title: String(localized: "Todas"), isOn: filters.isEmpty) {
                filters = VocabularyFilters()
            }
            // 3a criterion 25: the "Vence hoje" item of "Revisão".
            FilterChip(title: String(localized: "Vencem hoje"), isOn: filters.dueToday) {
                filters.dueToday.toggle()
            }
            FilterChip(title: String(localized: "Verbos"), isOn: filters.verbs) {
                filters.verbs.toggle()
            }
            FilterChip(title: String(localized: "Da captura"), isOn: filters.fromCapture) {
                filters.fromCapture.toggle()
            }
            filterMenu
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The filter button and its system menu with four checkable groups (criterion 16; 3a criterion 26).
    private var filterMenu: some View {
        Menu {
            if !classes.isEmpty {
                Section(String(localized: "Classe")) {
                    ForEach(classes, id: \.self) { wordClass in
                        Toggle(VocabularyFormatting.name(of: wordClass), isOn: binding(wordClass))
                    }
                }
            }
            Section(String(localized: "Origem")) {
                Toggle(String(localized: "Digitado"), isOn: binding(RecordOrigin.typed))
                Toggle(String(localized: "Seleção"), isOn: binding(RecordOrigin.selection))
                Toggle(String(localized: "Captura"), isOn: binding(RecordOrigin.capture))
                // 3c criterion 32 (AD-138): the contexts saved from the J3.
                Toggle(String(localized: "Escrita"), isOn: binding(RecordOrigin.writing))
            }
            Section(String(localized: "Data")) {
                Toggle(String(localized: "Últimos 7 dias"), isOn: binding(VocabularyPeriod.last7Days))
                Toggle(String(localized: "Últimos 30 dias"), isOn: binding(VocabularyPeriod.last30Days))
            }
            // 3a criterion 26: the four statuses, in `ReviewStatus.allCases` order.
            Section(String(localized: "Revisão")) {
                ForEach(ReviewStatus.allCases, id: \.self) { status in
                    Toggle(status.label, isOn: binding(status))
                }
            }
        } label: {
            Image(systemName: "line.3.horizontal.decrease")
                .font(.system(size: 11, weight: .medium))
                .frame(height: 22)
                .padding(.horizontal, 10)
                .background(FilterChip.offFill, in: Capsule())
                .contentShape(Capsule())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel(String(localized: "Filtros"))
    }

    private func binding(_ wordClass: VocabularyClass) -> Binding<Bool> {
        Binding(get: { filters.contains(wordClass) }, set: { filters.set(wordClass, $0) })
    }

    private func binding(_ origin: RecordOrigin) -> Binding<Bool> {
        Binding(get: { filters.origins.contains(origin) }, set: { filters.set(origin, $0) })
    }

    private func binding(_ period: VocabularyPeriod) -> Binding<Bool> {
        Binding(get: { filters.periods.contains(period) }, set: { filters.set(period, $0) })
    }

    private func binding(_ status: ReviewStatus) -> Binding<Bool> {
        Binding(get: { filters.statuses.contains(status) }, set: { filters.set(status, $0) })
    }
}

/// One chip (`.chip` / `.chip.on` of the canvas): 22 pt high, 12 pt text, the accent fill when
/// marked. A button-style `Toggle`, so VoiceOver reads it as a toggle with its checked state and it
/// joins the Tab order like the other controls (criterion 57).
private struct FilterChip: View {
    let title: String
    let isOn: Bool
    let action: () -> Void

    /// `--bg-fill` (#e8e8ed on white), adapting to dark mode.
    static let offFill = Color.primary.opacity(0.09)

    var body: some View {
        Toggle(title, isOn: Binding(get: { isOn }, set: { _ in action() }))
            .toggleStyle(.button)
            .buttonStyle(ChipButtonStyle(isOn: isOn))
    }
}

private struct ChipButtonStyle: ButtonStyle {
    let isOn: Bool
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12))
            .lineLimit(1)
            .foregroundStyle(isOn ? AnyShapeStyle(Color.white) : AnyShapeStyle(.primary))
            .frame(height: 22)
            .padding(.horizontal, 10)
            .background(isOn ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(FilterChip.offFill), in: Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.45)
            .contentShape(Capsule())
            .fixedSize()
    }
}

/// Lays the chips in rows, left to right, starting a new row when the next one does not fit.
private struct ChipFlowLayout: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(width: proposal.width ?? .infinity, subviews: subviews)
        let width = rows.map { $0.width }.max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func rows(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            if !current.indices.isEmpty, needed > width {
                rows.append(current)
                current = Row(indices: [index], width: size.width, height: size.height)
            } else {
                current.indices.append(index)
                current.width = needed
                current.height = max(current.height, size.height)
            }
        }
        if !current.indices.isEmpty { rows.append(current) }
        return rows
    }
}
