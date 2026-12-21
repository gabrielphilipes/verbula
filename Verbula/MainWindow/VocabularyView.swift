import AppKit
import Capabilities
import Lexicon
import Study
import SwiftUI
import Translate

/// J2 · Vocabulário, Proposta B (canvas frames `j2-b` and `j2-b-vazio`,
/// `.doan/canvases/3-main-window.html`, 2b criteria 1-14): the title with the count, the search, the
/// list of the active study language's words and the detail of the selected one. The rules (search,
/// order, count) are `VocabularyList` and `Vocabulary` in VerbulaKit. Phase 3a (criteria 22-27): each
/// row and the detail show the review status (`ReviewStatus`), computed at render time from the
/// review clock (`ReviewCenter.day`), so it moves at local midnight and after an answer without
/// reopening; "Vencem hoje" and the "Revisão" group filter by it. `MainWindowView` gives each study
/// language its own instance (`.id`), so changing the language clears the search and selects the
/// first word (2b criterion 12).
///
/// Extension points of phase 2b:
/// - S2 (filters): add the filters to `VocabularyQuery` and `VocabularyList.matches`, and the chips
///   and the filter menu where `listColumn` marks them; they bind to `query`.
/// - S3 (edit, criteria 19-28): "Editar" in `toolbarActions` opens the draft `edit`, and
///   `VocabularyEditView` replaces the detail; the list and the search are dimmed and inactive
///   meanwhile. Another study language recreates the view, which drops the draft (criterion 27).
/// - S4 (delete a word, criteria 29-34): the trash in `toolbarActions` and "Apagar palavra…" of the
///   edit ask for confirmation (`pendingDelete`); "Apagar" goes to `Vocabulary.deleteWord` and the
///   selection moves to the next word.
struct VocabularyView: View {
    let vocabulary: Vocabulary
    /// The review clock (3a criterion 22, H4): the status of each word is read with its `day`.
    let reviews: ReviewCenter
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
    /// The draft of "Editar" (criterion 19); `nil` when the detail shows.
    @State private var edit: WordEdit?
    /// The last "Salvar" did not reach the disk (criterion 28).
    @State private var saveFailed = false
    /// The word whose delete alert is shown (criterion 29).
    @State private var pendingDelete: VocabularyWord?
    /// "Não foi possível apagar. Tente de novo." (criterion 34).
    @State private var deleteFailed = false
    /// The detail column's width, for the edit's title bar (`j2-editar`).
    @State private var detailWidth: CGFloat = 0

    var body: some View {
        // Reading through `Vocabulary` observes its `revision`: a word saved in P2 shows here at once
        // (2b criterion 13).
        let all = vocabulary.words(studyLanguageID: studyLanguageID)
        // Reading `day` observes the review clock: the statuses and "Vencem hoje" follow midnight.
        let day = reviews.day
        let results = VocabularyList.results(all, matching: query, now: day.now, calendar: day.calendar)
        let selected = results.first { $0.id == selection }

        Group {
            if all.isEmpty {
                VocabularyEmptyView(translate: translate)
            } else {
                HStack(spacing: 0) {
                    listColumn(results, classes: VocabularyList.classes(in: all), day: day)
                        .frame(width: 300)
                        // Criterion 19: the list and the search are dimmed and inactive while editing.
                        .disabled(edit != nil)
                        .opacity(edit != nil ? 0.5 : 1)
                    Divider()
                    Group {
                        if let selected, edit?.wordID == selected.id {
                            VocabularyEditView(
                                edit: Binding(get: { edit ?? WordEdit(selected) }, set: { edit = $0 }),
                                vocabulary: vocabulary,
                                saveFailed: saveFailed,
                                deleteWord: { pendingDelete = selected }
                            )
                            .onExitCommand(perform: cancelEdit)
                        } else if let selected {
                            VocabularyDetailView(
                                word: selected, day: day, pair: pair, vocabulary: vocabulary, speech: speech,
                                voiceLanguage: voiceLanguage
                            )
                            .id(selected.id)
                        } else {
                            Color.clear
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(nsColor: .textBackgroundColor))
                    .onGeometryChange(for: CGFloat.self, of: \.size.width) { detailWidth = $0 }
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
        .alert(
            pendingDelete.map { VocabularyFormatting.deleteTitle($0.lemma) } ?? "",
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            presenting: pendingDelete
        ) { word in
            // Criteria 29, 30 (AD-070): "Apagar" in red, "Cancelar" the default; Esc cancels.
            Button(String(localized: "Apagar"), role: .destructive) { delete(word, in: results) }
            Button(String(localized: "Cancelar"), role: .cancel) {}
                .keyboardShortcut(.defaultAction)
        } message: { word in
            Text(VocabularyFormatting.deleteMessage(contexts: word.contexts.count))
        }
        // With Return on "Cancelar" the alert has no Esc button of its own.
        .modifier(EscapeCancels(isActive: pendingDelete != nil) { pendingDelete = nil })
        .alert(String(localized: "Não foi possível apagar. Tente de novo."), isPresented: $deleteFailed) {
            Button(String(localized: "OK")) {}
        }
        .onAppear { selectFirstIfNeeded(in: results) }
        .onChange(of: results.map(\.id)) { _, ids in
            // A word removed while edited (another path) drops its draft.
            if let edit, !ids.contains(edit.wordID) { cancelEdit() }
            selectFirstIfNeeded(in: results)
        }
        .onChange(of: selection) { _, _ in speech.stop() }
        .onDisappear { speech.stop() }
    }

    /// The study language's voice; `nil` hides "Ouvir" and "Lento" (2b criterion 7).
    private var voiceLanguage: String? {
        capabilities.voiceLanguage(for: pair.study)
    }

    // MARK: Toolbar

    /// "Editar" and the trash of `j2-b`, shown while a word is selected; while editing, the title
    /// "Editando" with the lemma, "Cancelar" and "Salvar" of `j2-editar` (criterion 19).
    @ViewBuilder
    private func toolbarActions(_ selected: VocabularyWord?) -> some View {
        if let edit, let selected, edit.wordID == selected.id {
            editBar(edit)
        } else if let selected {
            Button(String(localized: "Editar")) {
                saveFailed = false
                edit = WordEdit(selected)
            }
            Button {
                pendingDelete = selected
            } label: {
                Image(systemName: "trash")
                    .foregroundStyle(.red)
            }
            .help(String(localized: "Apagar palavra"))
            .accessibilityLabel(String(localized: "Apagar palavra"))
        } else {
            Color.clear
                .frame(width: 1, height: 1)
                .accessibilityHidden(true)
        }
    }

    /// The title bar of `j2-editar` over the detail column: "Editando" and the lemma as it was, then
    /// "Cancelar" (Esc) and "Salvar", disabled while the lemma or the translation is empty
    /// (criteria 19, 21, 26).
    @ViewBuilder
    private func editBar(_ edit: WordEdit) -> some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text(String(localized: "Editando"))
                    .font(.system(size: 15, weight: .semibold))
                Text(edit.original.lemma)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
        }
        // The toolbar lays the group out from its trailing edge with the buttons over the end of
        // this item: its width brings the title to the detail column's leading edge, as in the
        // frame, and the padding keeps a long lemma from running under the buttons.
        .padding(.trailing, Self.editButtonsWidth)
        .frame(width: max(Self.editButtonsWidth + 80, detailWidth - 5))
        Button(String(localized: "Cancelar"), action: cancelEdit)
            .keyboardShortcut(.cancelAction)
        Button(String(localized: "Salvar"), action: saveEdit)
            .buttonStyle(.borderedProminent)
            .disabled(!edit.canSave)
    }

    /// "Cancelar" and "Salvar" with their spacing (`j2-editar`).
    private static let editButtonsWidth: CGFloat = 140

    /// "Cancelar" and Esc (criterion 26): drops the draft without writing.
    private func cancelEdit() {
        edit = nil
        saveFailed = false
    }

    /// "Salvar" (criteria 22, 28): the draft goes to `Vocabulary.apply`; on failure the edit stays
    /// with its draft and the line.
    private func saveEdit() {
        guard let edit, edit.canSave else { return }
        do {
            try vocabulary.apply(edit)
            self.edit = nil
            saveFailed = false
        } catch {
            saveFailed = true
        }
    }

    /// "Apagar" of the alert (criteria 31, 34): the selection goes to the next word of the list, or
    /// the previous one when it was the last (none when it was the only one); a failure keeps the
    /// word, the edit and its draft, and shows the alert.
    private func delete(_ word: VocabularyWord, in results: [VocabularyWord]) {
        let next: VocabularyWord.ID? = results.firstIndex { $0.id == word.id }.flatMap { index in
            results.indices.contains(index + 1) ? results[index + 1].id
                : results.indices.contains(index - 1) ? results[index - 1].id : nil
        }
        do {
            try vocabulary.deleteWord(id: word.id)
        } catch {
            deleteFailed = true
            return
        }
        if edit?.wordID == word.id { cancelEdit() }
        selection = next
    }

    // MARK: List column

    private func listColumn(_ results: [VocabularyWord], classes: [VocabularyClass], day: ReviewDay) -> some View {
        VStack(spacing: 0) {
            searchField
                .padding(.horizontal, 12)
                .padding(.top, 10)
                .padding(.bottom, 8)
            // S2: the filter chips and the filter menu (`j2b-chips`), bound to `query` (2b criteria 15-17).
            // No bottom padding: the inset list's own top inset gives the ~36 pt of `j2-b` from
            // the chips to the first row's text.
            VocabularyFilterBar(filters: $query.filters, classes: classes)
                .padding(.horizontal, 12)
            if results.isEmpty {
                // 2b criterion 11: no match empties the list and the detail, as the J4 search.
                ContentUnavailableView.search(text: query.text)
                    .frame(maxHeight: .infinity)
            } else {
                List(selection: requiredSelection) {
                    ForEach(results) { word in
                        VocabularyRow(word: word, status: ReviewStatus.of(word.review, day: day))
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

/// One row of the list (2b criterion 5, 3a criterion 23): the lemma in bold and the translation under
/// it, and the review status with its colored dot on the trailing edge.
private struct VocabularyRow: View {
    let word: VocabularyWord
    let status: ReviewStatus

    var body: some View {
        // `.lrow` of the canvas: 13 semibold / 12, 7 pt above and below, 10 pt to the status.
        HStack(spacing: 10) {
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
            // `.st`: 11 pt, tertiary; the 8 pt dot 5 pt before the text.
            HStack(spacing: 5) {
                Circle()
                    .fill(VocabularyFormatting.color(of: status))
                    .frame(width: 8, height: 8)
                    .accessibilityHidden(true)
                Text(status.label)
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
            .fixedSize()
        }
        .padding(.vertical, 7)
        .padding(.horizontal, 2)
        .accessibilityElement(children: .combine)
    }
}
