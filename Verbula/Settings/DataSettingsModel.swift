import AppKit
import Observation
import Study
import SwiftData
import Translate
import UniformTypeIdentifiers

/// A6 · Dados (phase 3b, F6.4): the exports and "Apagar todos os dados". The rules that shape each
/// file live in `VerbulaKit/Sources/Study/Export/`; this model asks where to save, writes and shows
/// the failure line of the row that failed (AD-133).
@MainActor @Observable
final class DataSettingsModel {
    /// The rows of the tab; each one can show its own failure line.
    enum Item: Hashable { case anki, csv, full, erase }

    @ObservationIgnored let vocabulary: Vocabulary
    @ObservationIgnored let languages: StudyLanguages
    /// The store the full export reads in its own context, off the main thread (S3, criterion 17).
    @ObservationIgnored let container: ModelContainer

    /// The row whose last action failed (criteria 6, 12, 16, 23); cleared by the next action that works.
    private(set) var failed: Item?
    /// An export or the erase is running (criterion 17): every button is disabled.
    private(set) var isBusy = false

    init(vocabulary: Vocabulary, languages: StudyLanguages, container: ModelContainer) {
        self.vocabulary = vocabulary
        self.languages = languages
        self.container = container
    }

    /// Words of the active study language; 0 disables the Anki and CSV exports (criterion 7).
    var activeWordCount: Int {
        _ = vocabulary.revision
        guard let id = languages.active?.id else { return 0 }
        return vocabulary.wordCount(studyLanguageID: id)
    }

    /// "Inglês": the active study language as A2 names it.
    var activeLanguageName: String? {
        languages.active.map { LanguageNames.name(tag: $0.studyLanguage) }
    }

    // MARK: Anki (S1)

    /// Criterion 2: the save panel, then the door 1 file of the active language, written atomically.
    func exportAnki() {
        guard !isBusy, let active = languages.active, let name = activeLanguageName else { return }
        guard let url = askDestination(
            name: "Verbula – \(name) – \(Self.today()).txt", type: .plainText
        ) else { return }
        let text = AnkiExport.file(
            words: vocabulary.words(studyLanguageID: active.id),
            studyLanguage: name,
            className: VocabularyFormatting.name(of:)
        )
        write(Data(text.utf8), to: url, item: .anki)
    }

    // MARK: CSV (S2)

    /// Criterion 8: the save panel, then the door 2 file of the active language, written atomically.
    func exportCSV() {
        guard !isBusy, let active = languages.active, let name = activeLanguageName else { return }
        guard let url = askDestination(
            name: "Verbula – \(name) – \(Self.today()).csv", type: .commaSeparatedText
        ) else { return }
        let data = VocabularyCSV.file(
            words: vocabulary.words(studyLanguageID: active.id),
            day: ReviewDay(now: .now, calendar: .autoupdatingCurrent)
        )
        write(data, to: url, item: .csv)
    }

    // MARK: Full export (S3)

    /// Criteria 13–17: the save panel, then the door 3 `.zip` of every study language, built off the
    /// main thread while every button is disabled; a failure shows the row's line (criterion 16).
    func exportFull() {
        guard !isBusy else { return }
        guard let url = askDestination(
            name: "Verbula – exportação \(Self.today()).zip", type: .zip
        ) else { return }
        isBusy = true
        let container = container
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                Result { try FullExport.export(container: container, to: url) }
            }.value
            isBusy = false
            switch result {
            case .success: if failed == .full { failed = nil }
            case .failure: failed = .full
            }
        }
    }

    // MARK: Erase (S4)

    /// The `a6-c` alert (criteria 18, 25): only its "Apagar tudo" erases (Must never "Apagar sem confirmar").
    let erasure = EraseConfirmation()
    /// Erases everything and lets the app follow (`AppShell`): `StoreEraser`, the J1/J2 hook and
    /// `StoreCompactor`. Throws when nothing was erased (criterion 23).
    @ObservationIgnored var eraseAll: (@MainActor () async throws -> Void)?

    /// "Apagar…": shows the alert; nothing is erased yet.
    func askToErase() {
        guard !isBusy, eraseAll != nil else { return }
        erasure.ask()
    }

    /// "Cancelar", Esc or closing the alert (criterion 18).
    func cancelErase() {
        erasure.cancel()
    }

    /// "Apagar tudo" (criteria 19-23): every button is disabled while it runs; a failure shows the
    /// row's line, the next erase that works clears it.
    func confirmErase() {
        guard erasure.confirm(), let eraseAll else { return }
        isBusy = true
        Task {
            do {
                try await eraseAll()
                if failed == .erase { failed = nil }
            } catch {
                failed = .erase
            }
            isBusy = false
        }
    }

    // MARK: Writing

    /// `.atomic` writes a temporary file in the destination's folder and renames it, so a failed write
    /// leaves the destination as it was, on any volume (criteria 6, 12; Must never "Exportação incompleta").
    private func write(_ data: Data, to url: URL, item: Item) {
        do {
            try data.write(to: url, options: .atomic)
            if failed == item { failed = nil }
        } catch {
            failed = item
        }
    }

    /// The save panel; `nil` when cancelled (nothing is written).
    func askDestination(name: String, type: UTType) -> URL? {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = name
        panel.allowedContentTypes = [type]
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        NSApp.activate()
        return panel.runModal() == .OK ? panel.url : nil
    }

    /// `yyyy-MM-dd` in the local calendar, for the suggested names (Assumptions).
    static func today(_ date: Date = .now) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .autoupdatingCurrent
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}
