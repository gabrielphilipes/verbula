import Capabilities
import SwiftUI
import Writing

/// J3 · Escrever (canvas frames `j3-b`, `j3-vazio`, `.doan/canvases/3-main-window.html`; F7): the
/// editor of the active study language and the inspector with its corrections.
struct WritingView: View {
    let document: WritingDocument
    let pair: LanguagePair

    /// The card highlighted in the inspector and in the editor: the one under the caret or the
    /// last one clicked; the first one otherwise (`j3b-fix1`).
    @State private var activeID: Correction.ID?

    var body: some View {
        HStack(spacing: 0) {
            editor
            Divider()
            inspector
        }
        .navigationTitle(String(localized: "Escrever"))
        .toolbar {
            // A window toolbar with no items collapses to a 28 pt title bar (`HistoryView`).
            if #available(macOS 26.0, *) {
                ToolbarItem(placement: .primaryAction) { toolbarPlaceholder }
                    .sharedBackgroundVisibility(.hidden)
            } else {
                ToolbarItem(placement: .primaryAction) { toolbarPlaceholder }
            }
        }
    }

    private var active: Correction.ID? {
        let corrections = document.corrections
        if let activeID, corrections.contains(where: { $0.id == activeID }) { return activeID }
        return corrections.first?.id
    }

    // MARK: Editor

    private var editor: some View {
        WritingEditor(
            document: document,
            corrections: document.corrections,
            activeID: active,
            caretMoved: { location in
                if let under = document.corrections.first(where: { NSLocationInRange(location, $0.range) || NSMaxRange($0.range) == location }) {
                    activeID = under.id
                }
            }
        )
        .overlay(alignment: .topLeading) {
            // `j3v-placeholder` (criterion 3): teaches the next step until something is written.
            if document.text.isEmpty {
                Text("Escreva em \(LanguageNames.lowercased(pair.study)). As correções aparecem enquanto você escreve.")
                    .font(.system(size: 14.5))
                    .foregroundStyle(.tertiary)
                    .padding(.leading, 37)
                    .padding(.top, 24)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .overlay(alignment: .bottomLeading) {
            if !document.text.isEmpty {
                Text("Correções aparecem sublinhadas enquanto você escreve")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 36)
                    .padding(.vertical, 16)
                    .allowsHitTesting(false)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .textBackgroundColor))
    }

    // MARK: Inspector

    private var inspector: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Correções")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.tertiary)
                if document.corrections.isEmpty {
                    // `j3v-quiet`.
                    Text("As correções aparecem aqui.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.tertiary)
                } else {
                    ForEach(document.corrections) { correction in
                        CorrectionCard(
                            correction: correction,
                            isActive: correction.id == active,
                            select: { activeID = correction.id },
                            apply: { apply(correction) }
                        )
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(width: 290)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func apply(_ correction: Correction) {
        document.apply(correction.id)
        document.undoManager.setActionName(String(localized: "Aplicar correção"))
    }

    private var toolbarPlaceholder: some View {
        Color.clear
            .frame(width: 1, height: 1)
            .accessibilityHidden(true)
    }
}

/// `.fix` of `j3-b`: "original → correção" and its actions; `.fix.on` for the active one.
private struct CorrectionCard: View {
    let correction: Correction
    let isActive: Bool
    let select: () -> Void
    let apply: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Text(correction.original)
                    .strikethrough()
                    .foregroundStyle(Color.red)
                    .padding(.horizontal, 2)
                    .background(Color.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 3))
                Image(systemName: "arrow.right")
                    .font(.system(size: 10, weight: .semibold))
                    .accessibilityHidden(true)
                Text(correction.replacement)
                    .foregroundStyle(Color(red: 0x1D / 255, green: 0x7A / 255, blue: 0x34 / 255))
                    .padding(.horizontal, 2)
                    .background(Color.green.opacity(0.14), in: RoundedRectangle(cornerRadius: 3))
            }
            .font(.system(size: 12.5, weight: .semibold))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(String(localized: "\(correction.original) para \(correction.replacement)"))

            HStack(spacing: 6) {
                if isActive {
                    Button(String(localized: "Aplicar"), action: apply)
                        .buttonStyle(.borderedProminent)
                } else {
                    Button(String(localized: "Aplicar"), action: apply)
                }
            }
            .padding(.top, 2)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            isActive ? Color(nsColor: .textBackgroundColor) : Color(nsColor: .controlBackgroundColor).opacity(0),
            in: RoundedRectangle(cornerRadius: 8)
        )
        .overlay {
            if isActive {
                RoundedRectangle(cornerRadius: 8).strokeBorder(Color.accentColor, lineWidth: 1.5)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 8))
        .onTapGesture(perform: select)
    }
}
