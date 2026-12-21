import Study
import SwiftUI

/// A4 · Revisão (canvas frame `a4-a`, `.doan/canvases/4-settings.html`; 3a criteria 30-33): the daily
/// limits and the desired retention. Every write goes through `ReviewCenter.updateSettings`, so the
/// counters and today's queue follow at once (criterion 33); `ReviewSettings` clamps what is stored
/// (door 4).
struct ReviewSettingsView: View {
    let reviews: ReviewCenter

    var body: some View {
        // `settingsRevision` makes the view follow a write from elsewhere (A1, O5 or another field).
        let _ = reviews.settingsRevision
        VStack(alignment: .leading, spacing: SettingsForm.blockSpacing) {
            SettingsSection(String(localized: "Limites diários")) {
                LimitRow(
                    title: String(localized: "Cards novos por dia"),
                    value: reviews.settings.newCardsPerDay,
                    write: { value in reviews.updateSettings { $0.newCardsPerDay = value } }
                )
                SettingsRowDivider()
                LimitRow(
                    title: String(localized: "Revisões por dia"),
                    value: reviews.settings.reviewsPerDay,
                    write: { value in reviews.updateSettings { $0.reviewsPerDay = value } }
                )
            }
            SettingsSection(
                String(localized: "Agendamento (FSRS)"),
                footer: String(localized: "Retenção mais alta traz os cards de volta mais cedo e aumenta as revisões do dia.")
            ) {
                retention
            }
        }
        .padding(SettingsForm.padding)
        .frame(width: SettingsForm.width, alignment: .topLeading)
    }

    // MARK: Retenção desejada

    /// "Retenção desejada" with its description and the value, then the 70%-97% slider moving one
    /// point at a time (criterion 32). Applies to the next answers only (door 3).
    private var retention: some View {
        let points = Self.points(reviews.settings.desiredRetention)
        return VStack(spacing: 0) {
            HStack(spacing: 12) {
                SettingsRowLabel(
                    title: String(localized: "Retenção desejada"),
                    description: String(localized: "Chance de lembrar cada card no dia em que ele volta")
                )
                Text(verbatim: "\(points)%")
                    .font(.system(size: 13, weight: .semibold))
                    .monospacedDigit()
                    .accessibilityHidden(true)
            }
            .settingsRowPadding()
            SettingsRowDivider()
            HStack(spacing: 10) {
                Text(verbatim: "\(Self.minPoints)%")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Slider(
                    value: Binding(
                        get: { Double(points) },
                        set: { newValue in
                            let value = newValue.rounded() / 100
                            reviews.updateSettings { $0.desiredRetention = value }
                        }
                    ),
                    in: Double(Self.minPoints)...Double(Self.maxPoints),
                    step: 1
                )
                .controlSize(.small)
                .accessibilityLabel(String(localized: "Retenção desejada"))
                .accessibilityValue(Text(verbatim: "\(points)%"))
                Text(verbatim: "\(Self.maxPoints)%")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .settingsRowPadding()
        }
    }

    private static let minPoints = points(ReviewSettings.retentionRange.lowerBound)
    private static let maxPoints = points(ReviewSettings.retentionRange.upperBound)

    private static func points(_ retention: Double) -> Int { Int((retention * 100).rounded()) }
}

/// "Cards novos por dia" / "Revisões por dia" (`a4-a-new`, `a4-a-rev`): the label, a 44 pt field
/// with the number on the right and a stepper. Whole numbers 0-9999 (criterion 31); a value out of
/// range, or not a number, goes back to the last valid one when the field is left or submitted.
private struct LimitRow: View {
    let title: String
    /// The stored value.
    let value: Int
    let write: (Int) -> Void

    @State private var text = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.system(size: 13))
                .frame(maxWidth: .infinity, alignment: .leading)
            TextField(title, text: $text)
                .labelsHidden()
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(width: 52)
                .focused($isFocused)
                .onSubmit(commit)
            Stepper(
                title,
                value: Binding(get: { value }, set: { write($0) }),
                in: ReviewSettings.limitRange
            )
            .labelsHidden()
        }
        .frame(minHeight: 22)
        .settingsRowPadding()
        .onAppear { text = String(value) }
        // The stepper (or another writer) changed the stored value.
        .onChange(of: value) { _, newValue in text = String(newValue) }
        .onChange(of: isFocused) { _, focused in if !focused { commit() } }
    }

    /// Criterion 31: a whole number in range is stored; anything else shows the stored value again.
    private func commit() {
        if let number = ReviewSettings.limit(from: text) {
            if number != value { write(number) }
            text = String(number)
        } else {
            text = String(value)
        }
    }
}
