import AppKit
import Capabilities
import SwiftUI
import Translate

/// J4 · Histórico: header with the count, search, list grouped by day and the detail of the
/// selected record (criteria 24-29, 33). The rules (pair filter, search, grouping, count) are
/// `HistoryList` in VerbulaKit.
struct HistoryView: View {
    let store: HistoryStore
    /// Folder of the store on disk, revealed by the "not saved" banner.
    let storeFolder: URL
    let pair: LanguagePair
    let emptyActions: HistoryEmptyActions
    /// The detail's clickable words and their card (2a criterion 36).
    let words: HistoryWords

    @State private var query = ""
    @State private var selection: HistoryEntry.ID?
    @State private var speaker = HistorySpeaker()

    var body: some View {
        let all = HistoryList.entries(store.entries, in: pair)
        let results = HistoryList.search(all, query: query)
        let selected = results.first { $0.id == selection }

        Group {
            if all.isEmpty {
                HistoryEmptyView(actions: emptyActions)
            } else {
                HStack(spacing: 0) {
                    listColumn(results)
                        .frame(width: 300)
                    Divider()
                    Group {
                        if let selected {
                            HistoryDetailView(entry: selected, pair: pair, speaker: speaker, words: words)
                                .onChange(of: selected.id) { _, _ in
                                    speaker.stop()
                                    // The card belongs to the record it was opened from.
                                    words.close()
                                }
                        } else {
                            Color.clear
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(nsColor: .textBackgroundColor))
                }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            // Frame `j4-nao-salvo` (issue #5): the store fell back to memory.
            if !store.isPersistent {
                HistoryNotSavedBanner(storeFolder: storeFolder)
            }
        }
        .navigationTitle(String(localized: "Histórico"))
        .navigationSubtitle(HistoryFormatting.count(all.count))
        .toolbar {
            // Copy and listen live in each block of the detail (user request after the manual
            // test). The empty item keeps the 52 pt toolbar with the title and the count: a window
            // toolbar with no items collapses to a 28 pt title bar. On macOS 26 the item's shared
            // glass background is hidden, otherwise it shows as a thin divider at the trailing edge.
            if #available(macOS 26.0, *) {
                ToolbarItem(placement: .primaryAction) { toolbarPlaceholder }
                    .sharedBackgroundVisibility(.hidden)
            } else {
                ToolbarItem(placement: .primaryAction) { toolbarPlaceholder }
            }
        }
        .onAppear { selectFirstIfNeeded(in: results) }
        .onChange(of: pair) { _, _ in words.close() }
        .onChange(of: results.map(\.id)) { _, _ in selectFirstIfNeeded(in: results) }
    }

    // MARK: List column

    private func listColumn(_ results: [HistoryEntry]) -> some View {
        VStack(spacing: 0) {
            searchField
                .padding(.horizontal, 12)
                .padding(.top, 10)
                .padding(.bottom, 2)
            if results.isEmpty {
                ContentUnavailableView.search(text: query)
                    .frame(maxHeight: .infinity)
            } else {
                let now = Date()
                let calendar = Calendar.current
                // Day titles are plain rows, not `Section` headers: the canvas draws no sticky
                // header band, no separators and a white column.
                List(selection: requiredSelection) {
                    let sections = HistoryList.sections(results, now: now, calendar: calendar)
                    ForEach(sections) { section in
                        Text(HistoryFormatting.title(section.day, calendar: calendar))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                            // The inset list already leaves 10 pt above its first row.
                            .padding(.top, section.id == sections.first?.id ? 0 : 10)
                            .padding(.bottom, 4)
                            .listRowInsets(EdgeInsets(top: 0, leading: 2, bottom: 0, trailing: 2))
                            .listRowSeparator(.hidden)
                            .selectionDisabled()
                            .accessibilityAddTraits(.isHeader)
                        ForEach(section.entries) { entry in
                            HistoryRow(entry: entry, calendar: calendar)
                                .listRowInsets(EdgeInsets(top: 0, leading: 2, bottom: 0, trailing: 2))
                                .listRowSeparator(.hidden)
                                .tag(entry.id)
                        }
                    }
                }
                .listStyle(.inset)
                .scrollContentBackground(.hidden)
                .environment(\.defaultMinListRowHeight, 1)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color(nsColor: .textBackgroundColor))
    }

    /// Non-optional selection: clicking empty space in the list keeps the current record (and its
    /// detail) instead of clearing it; only choosing another row (click or ↑/↓) changes it. A
    /// record that leaves the results is replaced by the first visible one (`selectFirstIfNeeded`).
    private var requiredSelection: Binding<HistoryEntry.ID> {
        Binding(
            get: { selection ?? Self.noSelection },
            set: { selection = $0 }
        )
    }

    /// Placeholder while `selection` is still nil (before `onAppear` picks the first record).
    private static let noSelection = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField(String(localized: "Buscar no histórico"), text: $query)
                .textFieldStyle(.plain)
            if !query.isEmpty {
                Button {
                    query = ""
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

    // MARK: Actions

    private var toolbarPlaceholder: some View {
        Color.clear
            .frame(width: 1, height: 1)
            .accessibilityHidden(true)
    }

    private func selectFirstIfNeeded(in results: [HistoryEntry]) {
        guard !results.contains(where: { $0.id == selection }) else { return }
        selection = results.first?.id
    }
}

/// One row of the list: origin icon, source and translation on one line each, and the time.
private struct HistoryRow: View {
    let entry: HistoryEntry
    let calendar: Calendar

    var body: some View {
        // Sizes of the canvas `.hrow`: icon 15, text 12.5 / 11.5, time 11; 6.5 pt above and
        // below gives the 43 pt row pitch.
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: HistoryFormatting.symbol(for: entry.origin))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .frame(width: 15)
                .accessibilityLabel(HistoryFormatting.originName(entry.origin))
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.sourceText)
                    .font(.system(size: 12.5))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(entry.translatedText)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(verbatim: HistoryList.time(entry.createdAt, calendar: calendar))
                .font(.system(size: 11))
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 6.5)
        .accessibilityElement(children: .combine)
    }
}
