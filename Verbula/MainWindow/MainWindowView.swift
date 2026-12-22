import Capabilities
import Observation
import Study
import SwiftUI
import Translate

/// The section of the main window the sidebar shows (2b criterion 1). Owned by
/// `MainWindowController`, so P0 and ⌘2/⌘Y choose it too.
@MainActor @Observable
final class MainWindowNavigation {
    enum Section: Hashable { case review, vocabulary, writing, history, statistics }

    var section: Section = .history
}

/// J4 · Proposta B · Três colunas e foco (canvas frames `j4-b`, `j4-digitado`, `j4-vazio`,
/// `.doan/canvases/3-main-window.html`). Phase 1a: only "Histórico" works; the other sections
/// are shown disabled and without counters (AD-004, criterion 32). Phase 2b: "Vocabulário" (J2)
/// works and shows its count. Phase 3a: "Revisão" (J1) works and shows the "para hoje" counter; its
/// focus session collapses the sidebar (criterion 5). Phase 3c: "Escrever" (J3) works where the
/// on-device model writes in the pair.
struct MainWindowView: View {
    let store: HistoryStore
    let storeFolder: URL
    /// The active pair comes from here (AD-056); the window opens only once there is one.
    let languages: StudyLanguages
    /// "Gerenciar idiomas…" of the language menu (criterion 45).
    let manageLanguages: () -> Void
    let emptyActions: HistoryEmptyActions
    let words: HistoryWords
    let navigation: MainWindowNavigation
    /// The J2's words (2b S1), the same `Vocabulary` P1 and P2 save with.
    let vocabulary: Vocabulary
    let capabilities: LanguageCapabilities
    /// The review clock and counters (3a): the J2 statuses and the J5 read it.
    let reviews: ReviewCenter
    /// The J1 (phase 3a): its session and, through `reviews`, the "para hoje" counter.
    let reviewFlow: ReviewFlow
    /// The J3 texts (phase 3c), one per study language.
    let writing: WritingDocuments
    let writingSaver: WritingSaver

    /// Criterion 5: the focus session collapses the sidebar; leaving it shows the sidebar again.
    @State private var columnVisibility: NavigationSplitViewVisibility = .all

    var body: some View {
        if let pair = languages.activePair {
            content(pair: pair)
        }
    }

    private func content(pair: LanguagePair) -> some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            MainSidebar(
                pair: pair,
                languages: languages,
                manageLanguages: manageLanguages,
                navigation: navigation,
                vocabularyCount: languages.active.map { vocabulary.wordCount(studyLanguageID: $0.id) } ?? 0,
                reviewCount: reviewFlow.reviews.dueTodayCount,
                showsWriting: WritingDocuments.isAvailable(for: pair)
            )
                // The canvas title bar has only the traffic lights; the focus session (`j1-b`) also
                // draws the sidebar button.
                .toolbar(removing: reviewFlow.isFocused ? nil : .sidebarToggle)
                .navigationSplitViewColumnWidth(min: 190, ideal: 200, max: 260)
        } detail: {
            switch navigation.section {
            case .review:
                ReviewView(
                    flow: reviewFlow,
                    pair: pair,
                    capabilities: capabilities,
                    translate: emptyActions.translate,
                    showVocabulary: { navigation.section = .vocabulary }
                )
            case .vocabulary:
                if let active = languages.active {
                    VocabularyView(
                        vocabulary: vocabulary,
                        reviews: reviews,
                        studyLanguageID: active.id,
                        pair: pair,
                        capabilities: capabilities,
                        translate: emptyActions.translate
                    )
                    // 2b criterion 12: another language starts with the search (and S2's filters)
                    // cleared and its first word selected.
                    .id(active.id)
                }
            case .writing:
                if let active = languages.active {
                    WritingView(
                        document: writing.document(studyLanguageID: active.id, pair: pair),
                        pair: pair,
                        tone: Bindable(writing).tone,
                        saver: writingSaver,
                        studyLanguageID: active.id,
                        savedKeys: vocabulary.savedKeys(studyLanguageID: active.id)
                    )
                        .id(active.id)
                }
            case .statistics:
                // J5 (3a criteria 49-57): opens on the active language; its own menu never changes it.
                StatsView(vocabulary: vocabulary, reviews: reviews, languages: languages)
            default:
                HistoryView(store: store, storeFolder: storeFolder, pair: pair, emptyActions: emptyActions, words: words)
            }
        }
        // 3c criterion 31: the J3 "Salvar" translations run while the window is open (AD-009).
        .translationTask(writingSaver.provider.configuration) { session in
            await writingSaver.provider.run(with: session)
        }
        // 388 = 440 (the `j4-vazio` window) minus the 52 pt toolbar.
        .frame(minWidth: 760, minHeight: 388)
        // The J4 card belongs to the J4 detail.
        .onChange(of: navigation.section) { _, section in
            words.close()
            // Criterion 47: leaving the J1 ends its focus session; the answers stay saved.
            if section != .review { reviewFlow.exit() }
        }
        // Criterion 47: another study language ends the focus session.
        .onChange(of: languages.active?.id, initial: true) { _, id in
            reviewFlow.exit()
            // 3c criterion 7b: the previous language's requests stop.
            writing.activate(studyLanguageID: id)
            // 3c criterion 2: a pair without the J3 shows the new language's Vocabulário.
            if navigation.section == .writing, !WritingDocuments.isAvailable(for: pair) {
                navigation.section = .vocabulary
            }
        }
        .onChange(of: reviewFlow.isFocused, initial: true) { _, focused in
            withAnimation { columnVisibility = focused ? .detailOnly : .all }
        }
    }
}

/// Sidebar of the main window.
private struct MainSidebar: View {
    typealias Section = MainWindowNavigation.Section

    let pair: LanguagePair
    let languages: StudyLanguages
    let manageLanguages: () -> Void
    @Bindable var navigation: MainWindowNavigation
    /// 2b criterion 2: the active language's words; no counter with 0 (`j2-b-vazio`).
    let vocabularyCount: Int
    /// Phase 3a criterion 20: the cards for today ("Revisão 12"); no counter with 0 (`j1-b-em-dia`).
    let reviewCount: Int
    /// 3c criterion 1 (F7.5): "Escrever" exists only when the on-device model writes in the pair.
    let showsWriting: Bool

    var body: some View {
        List(selection: $navigation.section) {
            languageBlock
                .listRowSeparator(.hidden)
                .selectionDisabled()

            SwiftUI.Section(String(localized: "Estudo")) {
                Label(String(localized: "Revisão"), systemImage: "square.on.square")
                    .badge(reviewCount)
                    .tag(Section.review)
                Label(String(localized: "Vocabulário"), systemImage: "book")
                    .badge(vocabularyCount)
                    .tag(Section.vocabulary)
                if showsWriting {
                    Label(String(localized: "Escrever"), systemImage: "pencil")
                        .tag(Section.writing)
                }
            }
            SwiftUI.Section(String(localized: "Registro")) {
                Label(String(localized: "Histórico"), systemImage: "clock")
                    .tag(Section.history)
                // 3a criterion 49 (AD-119).
                Label(String(localized: "Estatísticas"), systemImage: "chart.bar")
                    .tag(Section.statistics)
            }
        }
        .listStyle(.sidebar)
    }

    /// "EN · Inglês · do português". A click opens the same items as the P0 submenu: the study
    /// languages with ✓ on the active one, a separator and "Gerenciar idiomas…" (criteria 31, 32, 45).
    private var languageBlock: some View {
        Menu {
            if let study = StudyMenu(languages) {
                ForEach(study.languages) { language in
                    Toggle(language.name, isOn: Binding(
                        get: { language.id == study.activeID },
                        set: { _ in languages.activate(language.id) }
                    ))
                }
            }
            Divider()
            Button(String(localized: "Gerenciar idiomas…"), action: manageLanguages)
        } label: {
            languageBlockLabel
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .accessibilityLabel(String(localized: "Idioma de estudo: \(LanguageNames.capitalized(pair.study)), do \(LanguageNames.lowercased(pair.native))"))
    }

    private var languageBlockLabel: some View {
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
        .contentShape(RoundedRectangle(cornerRadius: 8))
        .padding(.bottom, 6)
        .accessibilityElement(children: .ignore)
    }
}
