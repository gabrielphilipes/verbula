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
                            HistoryDetailView(entry: selected)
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
            if let selected {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button {
                        copy(selected)
                    } label: {
                        Label(String(localized: "Copiar"), systemImage: "doc.on.doc")
                    }
                    .help(String(localized: "Copiar a tradução"))

                    Button {
                        speaker.toggle(HistoryFormatting.studyText(of: selected, pair: pair), language: pair.study)
                    } label: {
                        Label(String(localized: "Ouvir"), systemImage: "speaker.wave.2")
                    }
                    .help(String(localized: "Ouvir o texto em \(LanguageNames.lowercased(pair.study))"))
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
                .padding(.bottom, 6)
            if results.isEmpty {
                ContentUnavailableView.search(text: query)
                    .frame(maxHeight: .infinity)
            } else {
                let now = Date()
                let calendar = Calendar.current
                List(selection: $selection) {
                    ForEach(HistoryList.sections(results, now: now, calendar: calendar)) { section in
                        Section(HistoryFormatting.title(section.day, calendar: calendar)) {
                            ForEach(section.entries) { entry in
                                HistoryRow(entry: entry, calendar: calendar)
                                    .tag(entry.id)
                            }
                        }
                    }
                }
                .listStyle(.inset)
                .scrollContentBackground(.hidden)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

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
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: HistoryFormatting.symbol(for: entry.origin))
                .foregroundStyle(.secondary)
                .frame(width: 16)
                .accessibilityLabel(HistoryFormatting.originName(entry.origin))
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.sourceText)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(entry.translatedText)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            Spacer(minLength: 4)
            Text(verbatim: HistoryList.time(entry.createdAt, calendar: calendar))
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
    }
}
