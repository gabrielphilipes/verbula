import Capabilities
import SwiftUI
import Translate

/// J4 · Proposta B · Três colunas e foco (canvas frames `j4-b`, `j4-digitado`, `j4-vazio`,
/// `.doan/canvases/3-main-window.html`). Phase 1a: only "Histórico" works; the other sections
/// are shown disabled and without counters (AD-004, criterion 32).
struct MainWindowView: View {
    let store: HistoryStore
    let storeFolder: URL
    /// The active pair comes from here (AD-056); the window opens only once there is one.
    let languages: StudyLanguages
    let emptyActions: HistoryEmptyActions

    var body: some View {
        if let pair = languages.activePair {
            content(pair: pair)
        }
    }

    private func content(pair: LanguagePair) -> some View {
        NavigationSplitView {
            MainSidebar(pair: pair)
                // The canvas title bar has only the traffic lights.
                .toolbar(removing: .sidebarToggle)
                .navigationSplitViewColumnWidth(min: 190, ideal: 200, max: 260)
        } detail: {
            HistoryView(store: store, storeFolder: storeFolder, pair: pair, emptyActions: emptyActions)
        }
        // 388 = 440 (the `j4-vazio` window) minus the 52 pt toolbar.
        .frame(minWidth: 760, minHeight: 388)
    }
}

/// Sidebar of the main window.
private struct MainSidebar: View {
    enum Section: Hashable { case review, vocabulary, writing, history, statistics }

    let pair: LanguagePair

    var body: some View {
        List(selection: .constant(Section.history)) {
            languageBlock
                .listRowSeparator(.hidden)
                .selectionDisabled()

            SwiftUI.Section(String(localized: "Estudo")) {
                row(String(localized: "Revisão"), symbol: "square.on.square", tag: .review)
                row(String(localized: "Vocabulário"), symbol: "book", tag: .vocabulary)
                row(String(localized: "Escrever"), symbol: "pencil", tag: .writing)
            }
            SwiftUI.Section(String(localized: "Registro")) {
                Label(String(localized: "Histórico"), systemImage: "clock")
                    .tag(Section.history)
                row(String(localized: "Estatísticas"), symbol: "chart.bar", tag: .statistics)
            }
        }
        .listStyle(.sidebar)
    }

    /// Disabled until its phase arrives (AD-004).
    private func row(_ title: String, symbol: String, tag: Section) -> some View {
        Label(title, systemImage: symbol)
            .tag(tag)
            .selectionDisabled()
            .disabled(true)
    }

    /// "EN · Inglês · do português" with no list to choose from (AD-010).
    private var languageBlock: some View {
        let code = (pair.study.languageCode?.identifier ?? pair.study.minimalIdentifier).uppercased()
        return HStack(spacing: 10) {
            Text(verbatim: code)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color.brand)
                .frame(width: 28, height: 28)
                .background(Color.brandTint, in: RoundedRectangle(cornerRadius: 6))
            VStack(alignment: .leading, spacing: 1) {
                Text(LanguageNames.capitalized(pair.study))
                    .font(.system(size: 13, weight: .semibold))
                Text("do \(LanguageNames.lowercased(pair.native))")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.down")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(8)
        .background(.background, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.separator))
        .padding(.bottom, 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Idioma de estudo: \(LanguageNames.capitalized(pair.study)), do \(LanguageNames.lowercased(pair.native))"))
    }
}
