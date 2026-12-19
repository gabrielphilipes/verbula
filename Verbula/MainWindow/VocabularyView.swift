import Capabilities
import Lexicon
import Study
import SwiftUI
import Translate

/// J2 · Vocabulário, Proposta B (canvas frames `j2-b` and `j2-b-vazio`,
/// `.doan/canvases/3-main-window.html`, 2b criteria 1-14): the title with the count, the search, the
/// list of the active study language's words and the detail of the selected one. The rules (search,
/// order, count) are `VocabularyList` and `Vocabulary` in VerbulaKit. Nothing of the review shows
/// until phase 3 (AD-066). `MainWindowView` gives each study language its own instance (`.id`), so
/// changing the language clears the search and selects the first word (2b criterion 12).
///
/// Extension points of phase 2b:
/// - S2 (filters): add the filters to `VocabularyQuery` and `VocabularyList.matches`, and the chips
///   and the filter menu where `listColumn` marks them; they bind to `query`.
/// - S3 (edit): "Editar" in `toolbarActions`; the edit replaces `VocabularyDetailView` for `selected`.
/// - S4 (delete a word): the trash in `toolbarActions`; after a delete, `selectFirstIfNeeded` keeps
///   a word selected (S4 picks the next one).
struct VocabularyView: View {
    let vocabulary: Vocabulary
    /// The active `StudyLanguage` (1c); its words are listed.
    let studyLanguageID: UUID
    let pair: LanguagePair
    let capabilities: LanguageCapabilities
    /// "Traduzir…" of the empty state: the same as the J4 empty state's (2b criterion 3).
    let translate: () -> Void

    @State private var query = VocabularyQuery()
    @State private var selection: VocabularyWord.ID?
    /// "Ouvir" and "Lento" of the detail (2b criterion 9), separate from P1's and the cards'.
    @State private var speech = SpeechController()

    var body: some View {
        // Reading through `Vocabulary` observes its `revision`: a word saved in P2 shows here at once
        // (2b criterion 13).
        let all = vocabulary.words(studyLanguageID: studyLanguageID)
        let results = VocabularyList.results(all, matching: query)
        let selected = results.first { $0.id == selection }

        Group {
            if all.isEmpty {
                VocabularyEmptyView(translate: translate)
            } else {
                HStack(spacing: 0) {
                    listColumn(results, classes: VocabularyList.classes(in: all))
                        .frame(width: 300)
                    Divider()
                    Group {
                        if let selected {
                            VocabularyDetailView(word: selected, pair: pair, vocabulary: vocabulary, speech: speech, voiceLanguage: voiceLanguage)
                                .id(selected.id)
                        } else {
                            Color.clear
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(nsColor: .textBackgroundColor))
                }
            }
        }
        .navigationTitle(String(localized: "Vocabulário"))
        .navigationSubtitle(VocabularyFormatting.count(all.count))
        .toolbar {
            // The empty state keeps the 52 pt toolbar with the title and the count, as in J4.
            if #available(macOS 26.0, *) {
                ToolbarItemGroup(placement: .primaryAction) { toolbarActions(all.isEmpty ? nil : selected) }
                    .sharedBackgroundVisibility(.hidden)
            } else {
                ToolbarItemGroup(placement: .primaryAction) { toolbarActions(all.isEmpty ? nil : selected) }
            }
        }
        .onAppear { selectFirstIfNeeded(in: results) }
        .onChange(of: results.map(\.id)) { _, _ in selectFirstIfNeeded(in: results) }
        .onChange(of: selection) { _, _ in speech.stop() }
        .onDisappear { speech.stop() }
    }

    /// The study language's voice; `nil` hides "Ouvir" and "Lento" (2b criterion 7).
    private var voiceLanguage: String? {
        capabilities.voiceLanguage(for: pair.study)
    }

    // MARK: Toolbar

    /// "Editar" and the trash of `j2-b`, shown while a word is selected. Their actions arrive with
    /// S3 (edit) and S4 (delete); until then they are drawn disabled (AD-004).
    @ViewBuilder
    private func toolbarActions(_ selected: VocabularyWord?) -> some View {
        if selected != nil {
            Button(String(localized: "Editar")) {}
                .disabled(true)
            Button {
            } label: {
                Image(systemName: "trash")
                    .foregroundStyle(.red)
            }
            .disabled(true)
            .accessibilityLabel(String(localized: "Apagar palavra"))
        } else {
            Color.clear
                .frame(width: 1, height: 1)
                .accessibilityHidden(true)
        }
    }

    // MARK: List column

    private func listColumn(_ results: [VocabularyWord], classes: [VocabularyClass]) -> some View {
        VStack(spacing: 0) {
            searchField
                .padding(.horizontal, 12)
                .padding(.top, 10)
                .padding(.bottom, 8)
            // S2: the filter chips and the filter menu (`j2b-chips`), bound to `query` (2b criteria 15-17).
            VocabularyFilterBar(filters: $query.filters, classes: classes)
                .padding(.horizontal, 12)
                .padding(.bottom, 10)
            if results.isEmpty {
                // 2b criterion 11: no match empties the list and the detail, as the J4 search.
                ContentUnavailableView.search(text: query.text)
                    .frame(maxHeight: .infinity)
            } else {
                List(selection: requiredSelection) {
                    ForEach(results) { word in
                        VocabularyRow(word: word)
                            .listRowInsets(EdgeInsets(top: 0, leading: 2, bottom: 0, trailing: 2))
                            .listRowSeparator(.hidden)
                            .tag(word.id)
                    }
                }
                .listStyle(.inset)
                .scrollContentBackground(.hidden)
                .environment(\.defaultMinListRowHeight, 1)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color(nsColor: .textBackgroundColor))
        // 2b criterion 18: a chip or a menu item filters at once and selects the first result (none
        // when empty), even when the selected word is still in the list.
        .onChange(of: query.filters) { _, _ in selection = results.first?.id }
    }

    /// Non-optional selection, as in J4: clicking empty space keeps the selected word; only another
    /// row (click or ↑/↓) changes it (2b criterion 6).
    private var requiredSelection: Binding<VocabularyWord.ID> {
        Binding(
            get: { selection ?? Self.noSelection },
            set: { selection = $0 }
        )
    }

    private static let noSelection = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField(String(localized: "Buscar palavra ou frase"), text: $query.text)
                .textFieldStyle(.plain)
            if !query.text.isEmpty {
                Button {
                    query.text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "Limpar busca"))
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
    }

    /// The first word of the results when the selected one is not among them (opening, another
    /// search, a word that left the list); none when the results are empty.
    private func selectFirstIfNeeded(in results: [VocabularyWord]) {
        guard !results.contains(where: { $0.id == selection }) else { return }
        selection = results.first?.id
    }
}

/// One row of the list (2b criterion 5): the lemma in bold and the translation under it, without the
/// review state of the frame (AD-066).
private struct VocabularyRow: View {
    let word: VocabularyWord

    var body: some View {
        // `.lrow` of the canvas: 13 semibold / 12, 7 pt above and below.
        VStack(alignment: .leading, spacing: 1) {
            Text(word.lemma)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
                .truncationMode(.tail)
            Text(word.translation)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 7)
        .padding(.horizontal, 2)
        .accessibilityElement(children: .combine)
    }
}
