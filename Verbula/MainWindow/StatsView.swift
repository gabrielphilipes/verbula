import Charts
import Study
import SwiftUI
import Translate

/// J5 · Estatísticas (canvas frame `j5-a`, `.doan/canvases/3-main-window.html`; 3a criteria 49-57,
/// AD-119): "Palavras salvas por semana", "Dias com revisão concluída" and "Taxa de acerto nas
/// revisões" of one study language over a period, with the PRD targets as dashed lines. The series
/// are `StudyStats` (VerbulaKit); this view only draws them with Swift Charts.
///
/// The language menu opens on the active study language and only changes what the J5 shows, never
/// the app's active language (Assumptions). Reading `Vocabulary` observes its `revision` and reading
/// `ReviewCenter.day` the review clock, so the panels follow an answer, a save and midnight.
struct StatsView: View {
    let vocabulary: Vocabulary
    let reviews: ReviewCenter
    let languages: StudyLanguages

    /// "Últimas 8 semanas" by default (criterion 50).
    @State private var period: StudyStatsPeriod = .standard
    /// The language chosen in the J5 menu; `nil` (or one no longer listed) is the active one.
    @State private var chosenLanguageID: UUID?
    /// The scroll view's height: two rows of panels share it down to a minimum (criterion 56).
    @State private var viewportHeight: CGFloat = 0

    var body: some View {
        let menu = StudyMenu(languages)
        let languageID = menu.flatMap { menu in
            menu.languages.contains { $0.id == chosenLanguageID } ? chosenLanguageID : menu.activeID
        }
        let stats = languageID.map(stats(studyLanguageID:))

        ScrollView {
            if let stats {
                content(stats)
            }
        }
        .onGeometryChange(for: CGFloat.self, of: \.size.height) { viewportHeight = $0 }
        .background(Color(nsColor: .windowBackgroundColor))
        .navigationTitle(String(localized: "Estatísticas"))
        .navigationSubtitle(String(localized: "Calculadas só neste Mac"))
        .toolbar {
            if #available(macOS 26.0, *) {
                ToolbarItemGroup(placement: .primaryAction) { toolbarMenus(menu, languageID: languageID) }
                    .sharedBackgroundVisibility(.hidden)
            } else {
                ToolbarItemGroup(placement: .primaryAction) { toolbarMenus(menu, languageID: languageID) }
            }
        }
    }

    private func stats(studyLanguageID: UUID) -> StudyStats {
        let day = reviews.day
        return StudyStats.make(
            wordCreatedAt: vocabulary.words(studyLanguageID: studyLanguageID).map(\.createdAt),
            logs: vocabulary.reviewLogs(studyLanguageID: studyLanguageID),
            period: period,
            calendar: day.calendar,
            now: day.now
        )
    }

    // MARK: Toolbar

    /// `j5a-range` and `j5a-lang`: the period and the study language, as pop-up menus (criteria 50, 57).
    @ViewBuilder
    private func toolbarMenus(_ menu: StudyMenu?, languageID: UUID?) -> some View {
        Picker(String(localized: "Período"), selection: $period) {
            ForEach(StudyStatsPeriod.allCases) { period in
                Text(StatsFormatting.name(of: period)).tag(period)
            }
        }
        .pickerStyle(.menu)
        .labelsHidden()
        .fixedSize()
        if let menu, let languageID {
            Picker(
                String(localized: "Idioma de estudo"),
                selection: Binding(get: { languageID }, set: { chosenLanguageID = $0 })
            ) {
                ForEach(menu.languages) { language in
                    Text(language.name).tag(language.id)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .fixedSize()
        }
    }

    // MARK: Panels

    /// `.stats-grid`: two panels side by side and the wide one under them, 14 pt apart, 16/18 pt
    /// padding. Each row takes half the height down to `minRowHeight`, then the panels scroll
    /// together (criterion 56).
    private func content(_ stats: StudyStats) -> some View {
        let emptyLine: CGFloat = stats.isEmpty ? 30 : 0
        let rowHeight = max(Self.minRowHeight, (viewportHeight - 32 - 14 - emptyLine) / 2)
        let labels = stats.weeks.map { StatsFormatting.weekLabel($0.start) }
        return VStack(alignment: .leading, spacing: 14) {
            if stats.isEmpty {
                // Criterion 54 (AD-119): zeros, "—" and this line on top.
                Text(String(localized: "Os gráficos se enchem conforme você salva e revisa palavras."))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(height: 16)
            }
            HStack(spacing: 14) {
                StatsCard(
                    title: String(localized: "Palavras salvas por semana"),
                    caption: StatsFormatting.savedCaption(stats.currentWeek)
                ) {
                    SavedWordsChart(weeks: stats.weeks, labels: labels)
                }
                StatsCard(
                    title: String(localized: "Dias com revisão concluída"),
                    caption: StatsFormatting.daysCaption(stats.currentWeek)
                ) {
                    CompletedDaysChart(weeks: stats.weeks, labels: labels)
                }
            }
            .frame(height: rowHeight)
            StatsCard(
                title: String(localized: "Taxa de acerto nas revisões"),
                caption: StatsFormatting.accuracyCaption(stats.currentWeek)
            ) {
                AccuracyChart(weeks: stats.weeks, labels: labels)
            }
            .frame(height: rowHeight)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
    }

    private static let minRowHeight: CGFloat = 230
}

// MARK: - Texts

/// The J5 texts that depend on values (criteria 50-55). No new String Catalog entries until phase 4
/// (AD-045), so the singulars are spelled out.
enum StatsFormatting {
    static func name(of period: StudyStatsPeriod) -> String {
        switch period {
        case .fourWeeks: String(localized: "Últimas 4 semanas")
        case .eightWeeks: String(localized: "Últimas 8 semanas")
        case .twelveWeeks: String(localized: "Últimas 12 semanas")
        case .sixMonths: String(localized: "Últimos 6 meses")
        }
    }

    /// "15 dez": the Monday that starts the week.
    static func weekLabel(_ start: Date) -> String {
        WordCardFormatting.dayMonth(start, locale: LanguageNames.interfaceLocale)
    }

    /// "18 nesta semana · alvo 15" (criterion 51).
    static func savedCaption(_ week: StudyStats.Week) -> String {
        String(localized: "\(week.savedWords) nesta semana · alvo \(StudyStats.savedWordsTarget)")
    }

    /// "3 de 4 dias nesta semana até agora · alvo 5 de 7" (criterion 52).
    static func daysCaption(_ week: StudyStats.Week) -> String {
        let days = week.elapsedDays == 1 ? String(localized: "dia") : String(localized: "dias")
        return String(
            localized: "\(week.completedDays) de \(week.elapsedDays) \(days) nesta semana até agora · alvo \(StudyStats.completedDaysTarget) de 7"
        )
    }

    /// "87% nesta semana · alvo 85% · só “errei” conta como erro"; "—" without answers (criteria 53,
    /// 54; AD-113: everything but "Errei" is a correct answer).
    static func accuracyCaption(_ week: StudyStats.Week) -> String {
        let value = week.accuracyPercent.map { "\($0)%" } ?? "—"
        return String(
            localized: "\(value) nesta semana · alvo \(StudyStats.accuracyTargetPercent)% · só “errei” conta como erro"
        )
    }

    /// "Semana de 15 dez" (criterion 55).
    static func weekAccessibility(_ label: String) -> String {
        String(localized: "Semana de \(label)")
    }

    /// "18 palavras" / "1 palavra" (criterion 55).
    static func words(_ count: Int) -> String {
        count == 1 ? String(localized: "1 palavra") : String(localized: "\(count) palavras")
    }

    /// The legend and VoiceOver names of a day (criteria 52, 55).
    static func name(of status: StudyStats.DayStatus) -> String {
        switch status {
        case .completed: String(localized: "revisão concluída")
        case .notCompleted: String(localized: "sem revisão")
        case .upcoming: String(localized: "a vir")
        }
    }

    /// The labels of an axis of `count` weeks, one every `stride`, counted back from the current week.
    static func shownLabels(_ labels: [String], stride: Int) -> [String] {
        let last = labels.count - 1
        return labels.enumerated().filter { (last - $0.offset) % max(1, stride) == 0 }.map(\.element)
    }
}

// MARK: - Card

/// `.chart-card`: the title (13 semibold), the caption (11.5, secondary) and the chart filling the
/// rest; control background, 10 pt corners, a hairline border.
private struct StatsCard<Content: View>: View {
    let title: String
    let caption: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            Text(caption)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .lineLimit(2)
            content
                .padding(.top, 8)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(nsColor: .separatorColor).opacity(0.5)))
    }
}

/// The dashed target line of the three panels (`stroke-dasharray="4 3"`, label color 2).
private let targetStroke = StrokeStyle(lineWidth: 1.2, dash: [4, 3])

// MARK: - Palavras salvas por semana

/// `j5a-bars`: a bar per week, the past ones at 55 % of the accent and the current one full with its
/// value on top; the target 15 as a dashed line labelled "alvo 15" (criterion 51).
private struct SavedWordsChart: View {
    let weeks: [StudyStats.Week]
    let labels: [String]

    var body: some View {
        let top = max(20, Int((Double(weeks.map(\.savedWords).max() ?? 0) / 5).rounded(.up)) * 5)
        Chart {
            ForEach(Array(weeks.enumerated()), id: \.offset) { index, week in
                let isCurrent = index == weeks.count - 1
                BarMark(
                    x: .value("Semana", labels[index]),
                    y: .value("Palavras", week.savedWords),
                    width: .ratio(0.55)
                )
                .foregroundStyle(Color.accentColor.opacity(isCurrent ? 1 : 0.55))
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4))
                .annotation(position: .top, spacing: 3) {
                    if isCurrent {
                        Text(verbatim: "\(week.savedWords)")
                            .font(.system(size: 11, weight: .semibold))
                    }
                }
                .accessibilityLabel(StatsFormatting.weekAccessibility(labels[index]))
                .accessibilityValue(StatsFormatting.words(week.savedWords))
            }
            RuleMark(y: .value("Alvo", StudyStats.savedWordsTarget))
                .lineStyle(targetStroke)
                .foregroundStyle(.secondary)
                .annotation(position: .top, alignment: .leading, spacing: 2) {
                    Text(String(localized: "alvo \(StudyStats.savedWordsTarget)"))
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
                .accessibilityHidden(true)
        }
        .chartXScale(domain: labels)
        .chartYScale(domain: 0...top)
        .chartXAxis {
            AxisMarks(values: StatsFormatting.shownLabels(labels, stride: (labels.count + 7) / 8)) {
                AxisValueLabel().font(.system(size: 9.5))
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .stride(by: Double(max(5, top / 4)))) {
                AxisGridLine()
                AxisValueLabel().font(.system(size: 10))
            }
        }
    }
}

// MARK: - Dias com revisão concluída

/// `j5a-cal`: a column per week and a row per day from Monday ("S T Q Q S S D"): accent for
/// "revisão concluída", fill for "sem revisão", a dashed outline for "a vir"; the legend under it
/// (criterion 52).
private struct CompletedDaysChart: View {
    let weeks: [StudyStats.Week]
    let labels: [String]

    @State private var size: CGSize = .zero

    /// Monday first, as the frame.
    private static let dayRows = (0..<7).map(String.init)
    private static let dayLetters = ["S", "T", "Q", "Q", "S", "S", "D"]
    private static let legendOrder: [StudyStats.DayStatus] = [.completed, .notCompleted, .upcoming]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            chart
            legend
        }
    }

    private var chart: some View {
        // 15 pt cells as in the frame, smaller when the weeks or the height do not leave room.
        let byWidth = (size.width - 30) / CGFloat(max(weeks.count, 1)) - 4
        let byHeight = (size.height - 22) / 7 - 4
        let cell = max(4, min(15, byWidth, byHeight))
        return Chart {
            ForEach(Array(weeks.enumerated()), id: \.offset) { index, week in
                ForEach(Array(week.days.enumerated()), id: \.offset) { row, day in
                    PointMark(
                        x: .value("Semana", labels[index]),
                        y: .value("Dia", Self.dayRows[row])
                    )
                    .symbol {
                        DayCell(status: day.status, size: cell)
                    }
                    .accessibilityLabel(StatsFormatting.weekLabel(day.date))
                    .accessibilityValue(StatsFormatting.name(of: day.status))
                }
            }
        }
        .chartXScale(domain: labels)
        .chartYScale(domain: Self.dayRows)
        .chartXAxis {
            AxisMarks(values: StatsFormatting.shownLabels(labels, stride: (labels.count + 3) / 4)) {
                AxisValueLabel().font(.system(size: 10))
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: Self.dayRows) { value in
                AxisValueLabel {
                    if let row = value.as(String.self).flatMap(Int.init) {
                        Text(verbatim: Self.dayLetters[row])
                            .font(.system(size: 10))
                    }
                }
            }
        }
        .onGeometryChange(for: CGSize.self, of: \.size) { size = $0 }
    }

    private var legend: some View {
        HStack(spacing: 16) {
            ForEach(Array(Self.legendOrder.enumerated()), id: \.offset) { _, status in
                HStack(spacing: 5) {
                    DayCell(status: status, size: 11)
                    Text(StatsFormatting.name(of: status))
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.leading, 24)
        .accessibilityHidden(true)
    }
}

/// One day of the grid: accent, `--bg-fill` or a dashed outline; corners at a quarter of the side.
private struct DayCell: View {
    let status: StudyStats.DayStatus
    let size: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.24)
        Group {
            switch status {
            case .completed: shape.fill(Color.accentColor)
            case .notCompleted: shape.fill(Color.primary.opacity(0.09))
            case .upcoming: shape.strokeBorder(Color(nsColor: .separatorColor), style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
            }
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Taxa de acerto nas revisões

/// `j5a-line`: the weekly rate as a line, the current week's point with its value; a week without
/// answers has no point (criterion 53); the target 85 % as a dashed line labelled "alvo 85%".
private struct AccuracyChart: View {
    let weeks: [StudyStats.Week]
    let labels: [String]

    var body: some View {
        let values = weeks.compactMap(\.accuracyPercent)
        // 70 %…95 % as in the frame, widened to fit the values.
        let low = min(70, ((values.min() ?? 70) / 5) * 5)
        let high = min(100, max(95, (((values.max() ?? 95) + 4) / 5) * 5))
        let step = high - low > 40 ? 10 : 5
        let current = weeks.count - 1
        Chart {
            ForEach(Array(weeks.enumerated()), id: \.offset) { index, week in
                if let percent = week.accuracyPercent {
                    LineMark(
                        x: .value("Semana", labels[index]),
                        y: .value("Acerto", percent)
                    )
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .foregroundStyle(Color.accentColor)
                    .accessibilityLabel(StatsFormatting.weekAccessibility(labels[index]))
                    .accessibilityValue(Text(verbatim: "\(percent)%"))
                    if index == current {
                        PointMark(
                            x: .value("Semana", labels[index]),
                            y: .value("Acerto", percent)
                        )
                        .symbolSize(60)
                        .foregroundStyle(Color.accentColor)
                        .annotation(position: .topLeading, spacing: 2) {
                            Text(verbatim: "\(percent)%")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .accessibilityHidden(true)
                    }
                }
            }
            RuleMark(y: .value("Alvo", StudyStats.accuracyTargetPercent))
                .lineStyle(targetStroke)
                .foregroundStyle(.secondary)
                .annotation(position: .bottom, alignment: .trailing, spacing: 3) {
                    Text(String(localized: "alvo \(StudyStats.accuracyTargetPercent)%"))
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
                .accessibilityHidden(true)
        }
        .chartXScale(domain: labels)
        .chartYScale(domain: low...high)
        .chartXAxis {
            AxisMarks(values: StatsFormatting.shownLabels(labels, stride: (labels.count + 7) / 8)) {
                AxisValueLabel().font(.system(size: 9.5))
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .stride(by: Double(step))) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let percent = value.as(Double.self) {
                        Text(verbatim: "\(Int(percent.rounded()))%").font(.system(size: 10))
                    }
                }
            }
        }
    }
}
