import AppKit
import Capabilities
import SwiftUI
import Translate

/// J4 · Histórico: header with the count, search, list grouped by day and the detail of the
/// selected record (criteria 24-29, 33). The rules (pair filter, search, grouping, count) are
/// `HistoryList` in VerbulaKit.
struct HistoryView: View {
    let store: HistoryStore
    let pair: LanguagePair
    let onTranslate: () -> Void

    @State private var query = ""
    @State private var selection: HistoryEntry.ID?
    @State private var speaker = HistorySpeaker()

    var body: some View {
        let all = HistoryList.entries(store.entries, in: pair)
        let results = HistoryList.search(all, query: query)
        let selected = results.first { $0.id == selection }

        Group {
            if all.isEmpty {
                HistoryEmptyView(onTranslate: onTranslate)
            } else {
                HStack(spacing: 0) {
                    listColumn(results)
                        .frame(width: 300)
                    Divider()
                    Group {
                        if let selected {
                            HistoryDetailView(entry: selected, speaker: speaker)
                        } else {
                            Color.clear
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(nsColor: .textBackgroundColor))
                }
            }
        }
        .navigationTitle(String(localized: "Histórico"))
        .navigationSubtitle(HistoryFormatting.count(all.count))
        .toolbar {
            // One item with both buttons: the canvas draws two separate bordered buttons with a
            // gap, which toolbar items do not leave. With nothing selected the item stays as an empty
            // placeholder: a window toolbar with no items collapses to a 28 pt title bar, and
            // `j4-vazio` keeps the 52 pt toolbar with the title and the count.
            ToolbarItem(placement: .primaryAction) {
                if let selected {
                    HStack(spacing: 10) {
                        Button {
                            copy(selected)
                        } label: {
                            Label(String(localized: "Copiar"), systemImage: "doc.on.doc")
                                // Icon and text, as the `j4-b` toolbar draws them (icon-only otherwise).
                                .labelStyle(.titleAndIcon)
                        }
                        .help(String(localized: "Copiar a tradução"))

                        Button {
                            speaker.toggle(HistoryFormatting.studyText(of: selected, pair: pair), language: pair.study)
                        } label: {
                            Label(String(localized: "Ouvir"), systemImage: "speaker.wave.2")
                                .labelStyle(.titleAndIcon)
                        }
                        .help(String(localized: "Ouvir o texto em \(LanguageNames.lowercased(pair.study))"))
                    }
                    .buttonStyle(.bordered)
                } else {
                    Color.clear
                        .frame(width: 1, height: 1)
                        .accessibilityHidden(true)
                }
            }
        }
        .onAppear { selectFirstIfNeeded(in: results) }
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

    private func selectFirstIfNeeded(in results: [HistoryEntry]) {
        guard !results.contains(where: { $0.id == selection }) else { return }
        selection = results.first?.id
    }

    private func copy(_ entry: HistoryEntry) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(entry.translatedText, forType: .string)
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
