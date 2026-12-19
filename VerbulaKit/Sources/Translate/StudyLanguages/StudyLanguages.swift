import Capabilities
import Foundation
import Observation
import SwiftData
import os

/// Value copy of a `StudyLanguage`, used by the rules and the views.
public struct StudyLanguageEntry: Sendable, Hashable, Identifiable {
    public let id: UUID
    /// Canonical tag (`LanguageTag`).
    public let nativeLanguage: String
    /// Canonical tag (`LanguageTag`).
    public let studyLanguage: String
    public let createdAt: Date
    public let archivedAt: Date?

    public init(_ language: StudyLanguage) {
        id = language.id
        nativeLanguage = language.nativeLanguage
        studyLanguage = language.studyLanguage
        createdAt = language.createdAt
        archivedAt = language.archivedAt
    }

    public var isArchived: Bool { archivedAt != nil }
}

/// The study languages (F1.4, AD-049) and the active one (door 3, AD-056): the single source of the
/// active pair. This type only creates or archives rows (`archivedAt`), never deletes them ("Perder
/// dados"); the one path that deletes a row is A2's "Apagar de vez" (`Vocabulary.deleteStudyLanguage`,
/// 2b AD-068), which then calls `didDelete(_:)`. The list of a native language is in the order the
/// languages were added (AD-073).
@MainActor @Observable
public final class StudyLanguages {
    /// `UserDefaults` key of the active study language (door 3): its UUID as text.
    public static let activeIDKey = "studyLanguage.activeID"

    /// Every row, archived ones included, oldest first.
    public private(set) var entries: [StudyLanguageEntry] = []
    /// The active study language; `nil` until the onboarding chooses one (or the store lost it).
    public private(set) var active: StudyLanguageEntry?

    /// Turns a stored tag into the variant the system APIs take (`LanguageCatalog.systemLanguage(for:)`,
    /// door 2). Until the catalog is read, the tag itself.
    @ObservationIgnored public var systemLanguage: (String) -> Locale.Language = { Locale.Language(identifier: $0) } {
        didSet { activeChanged() }
    }
    /// Called whenever the active pair changes (AppKit parts that do not observe: the translation
    /// controller, `Triggers`, P0).
    @ObservationIgnored public var onActivePairChange: (@MainActor (LanguagePair?) -> Void)?

    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "io.github.gabrielphilipes.verbula",
        category: "study-languages"
    )

    public init(container: ModelContainer, defaults: UserDefaults, now: @escaping () -> Date = Date.init) {
        self.context = container.mainContext
        self.defaults = defaults
        self.now = now
        reload()
        let id = defaults.string(forKey: Self.activeIDKey).flatMap(UUID.init(uuidString:))
        active = entries.first { $0.id == id && !$0.isArchived }
    }

    /// The pair of the active study language, in the system's variants.
    public var activePair: LanguagePair? {
        active.map { pair(of: $0) }
    }

    public func pair(of entry: StudyLanguageEntry) -> LanguagePair {
        LanguagePair(native: systemLanguage(entry.nativeLanguage), study: systemLanguage(entry.studyLanguage))
    }

    /// Not archived study languages of `native`, in the order they were added (P0 submenu, A2 list).
    public func languages(native: String) -> [StudyLanguageEntry] {
        entries.filter { $0.nativeLanguage == native && !$0.isArchived }
    }

    // MARK: Rules

    /// Criterion 58 (app launch): keeps the stored active language when it exists and is not
    /// archived; otherwise activates the first not archived language of the same native (or of the
    /// list, when the stored one is unknown). Returns whether there is an active language; `false`
    /// sends the app back to O1.
    @discardableResult
    public func resolveActive() -> Bool {
        if active == nil {
            let id = defaults.string(forKey: Self.activeIDKey).flatMap(UUID.init(uuidString:))
            let stored = entries.first { $0.id == id }
            let candidates = entries.filter { !$0.isArchived }
            let replacement = stored.map { old in candidates.first { $0.nativeLanguage == old.nativeLanguage } }
                ?? candidates.first
            if let replacement { setActive(replacement) }
        }
        return active != nil
    }

    /// Criterion 10 (O2 "Continuar"): finds or creates the (native, study) row, clears `archivedAt`
    /// and makes it the active language. The same pair twice creates nothing.
    @discardableResult
    public func choose(native: String, study: String) -> StudyLanguageEntry {
        let row = findOrCreate(native: native, study: study)
        row.archivedAt = nil
        save()
        reload()
        let entry = entries.first { $0.id == row.id } ?? StudyLanguageEntry(row)
        setActive(entry)
        return entry
    }

    /// First-run O2 "Continuar" (S1): chooses the pair as in criterion 10 and undoes the earlier
    /// picks of the same onboarding, so "Voltar" and another study language leave only the last
    /// one. A row this onboarding created and then replaced is archived (never deleted, "Perder
    /// dados"); a row that existed before gets back its own `archivedAt`.
    @discardableResult
    public func choose(native: String, study: String, picks: inout OnboardingPicks) -> StudyLanguageEntry {
        let existing = find(native: native, study: study)
        if let existing, !picks.created.contains(existing.id), !picks.originalArchivedAt.keys.contains(existing.id) {
            picks.originalArchivedAt[existing.id] = existing.archivedAt
        }
        let entry = choose(native: native, study: study)
        if existing == nil { picks.created.insert(entry.id) }
        var undid = false
        for id in picks.created where id != entry.id {
            if let row = fetch(id), row.archivedAt == nil {
                row.archivedAt = now()
                undid = true
            }
        }
        for (id, archivedAt) in picks.originalArchivedAt where id != entry.id {
            if let row = fetch(id), row.archivedAt != archivedAt {
                row.archivedAt = archivedAt
                undid = true
            }
        }
        guard undid else { return entry }
        save()
        reload()
        return entries.first { $0.id == entry.id } ?? entry
    }

    /// Criterion 41 (AD-053): archives the language; when it was the active one, the first not
    /// archived language of the same native becomes active. Refuses the last one of the list
    /// (criterion 42). Returns whether it archived.
    @discardableResult
    public func archive(_ id: StudyLanguageEntry.ID) -> Bool {
        guard let row = fetch(id), row.archivedAt == nil,
              languages(native: row.nativeLanguage).count > 1 else { return false }
        let wasActive = active?.id == id
        row.archivedAt = now()
        save()
        reload()
        if wasActive, let first = languages(native: row.nativeLanguage).first {
            setActive(first)
        }
        return true
    }

    /// 2b criterion 36 (AD-068): "Apagar de vez" needs a not archived language that is not the only
    /// one of its native's list.
    public func canDelete(_ id: StudyLanguageEntry.ID) -> Bool {
        guard let entry = entries.first(where: { $0.id == id && !$0.isArchived }) else { return false }
        return languages(native: entry.nativeLanguage).count > 1
    }

    /// 2b criterion 39 (AD-068, AD-073): the row `id` was deleted from the store. Reads the rows
    /// again; when it was the active language, the first of its native's list becomes active, as
    /// when archiving (AD-053).
    public func didDelete(_ id: StudyLanguageEntry.ID) {
        let deleted = entries.first { $0.id == id }
        reload()
        guard let deleted, active?.id == id else { return }
        if let first = languages(native: deleted.nativeLanguage).first {
            setActive(first)
        } else {
            active = nil
            activeChanged()
        }
    }

    /// Makes `id` the active language (P0 submenu, main window picker).
    public func activate(_ id: StudyLanguageEntry.ID) {
        guard let entry = entries.first(where: { $0.id == id && !$0.isArchived }) else { return }
        setActive(entry)
    }

    /// Criterion 40 (A2 "+"): finds or creates the (native, study) row and clears `archivedAt`,
    /// without making it active (Q5). An archived language comes back as the same row.
    @discardableResult
    public func add(native: String, study: String) -> StudyLanguageEntry {
        let row = findOrCreate(native: native, study: study)
        row.archivedAt = nil
        save()
        reload()
        return entries.first { $0.id == row.id } ?? StudyLanguageEntry(row)
    }

    /// Criterion 39: the study language that is the only one in the active native's list. The A2
    /// native picker disables it, so changing the native never leaves the list empty.
    public var soleStudyLanguage: String? {
        guard let active else { return nil }
        let list = languages(native: active.nativeLanguage)
        return list.count == 1 ? list[0].studyLanguage : nil
    }

    /// Criterion 38 (Q1, AD-049): for each not archived study language of the current native, finds
    /// or creates (and unarchives) the pair (`native`, study), skipping the study equal to `native`
    /// and the pairs `pairSupported` refuses. The active language becomes the new native's pair of
    /// the same study, or the first of its list. The rows of the previous native stay unchanged.
    /// Changes nothing and returns `false` when the new list would be empty.
    @discardableResult
    public func changeNative(
        to native: String,
        pairSupported: (_ native: String, _ study: String) async -> Bool
    ) async -> Bool {
        guard let current = active, current.nativeLanguage != native else { return false }
        let studies = await studiesCarriedOver(from: current.nativeLanguage, to: native, pairSupported: pairSupported)
        guard !studies.isEmpty || !languages(native: native).isEmpty else { return false }
        carryOver(studies, to: native)
        let list = languages(native: native)
        guard let target = list.first(where: { $0.studyLanguage == current.studyLanguage }) ?? list.first else {
            return false
        }
        setActive(target)
        return true
    }

    /// Criterion 51: "Continuar" on O2 in the review mode. When `native` differs from the active
    /// language's native, the study languages of the previous native are carried over as in
    /// criterion 38 (without activating them); then the chosen pair is found or created, unarchived
    /// and made active as in criterion 10. Nothing is archived or deleted (Q10).
    @discardableResult
    public func choose(
        native: String,
        study: String,
        carryingOver pairSupported: (_ native: String, _ study: String) async -> Bool
    ) async -> StudyLanguageEntry {
        if let current = active, current.nativeLanguage != native {
            let studies = await studiesCarriedOver(from: current.nativeLanguage, to: native, pairSupported: pairSupported)
            carryOver(studies.filter { $0 != study }, to: native)
        }
        return choose(native: native, study: study)
    }

    /// Criterion 38: the not archived study languages of `previous` that form a supported pair with
    /// `native`, without `native` itself.
    private func studiesCarriedOver(
        from previous: String,
        to native: String,
        pairSupported: (_ native: String, _ study: String) async -> Bool
    ) async -> [String] {
        var studies: [String] = []
        for entry in languages(native: previous) where entry.studyLanguage != native {
            if await pairSupported(native, entry.studyLanguage) { studies.append(entry.studyLanguage) }
        }
        return studies
    }

    /// Finds or creates (and unarchives) the pair (`native`, study) for each of `studies`.
    private func carryOver(_ studies: [String], to native: String) {
        guard !studies.isEmpty else { return }
        for study in studies {
            findOrCreate(native: native, study: study).archivedAt = nil
        }
        save()
        reload()
    }

    // MARK: Storage

    private func setActive(_ entry: StudyLanguageEntry) {
        defaults.set(entry.id.uuidString, forKey: Self.activeIDKey)
        guard entry != active else { return }
        active = entry
        activeChanged()
    }

    private func activeChanged() {
        onActivePairChange?(activePair)
    }

    @discardableResult
    private func findOrCreate(native: String, study: String) -> StudyLanguage {
        // Always fetch first: `#Unique` would turn a second insert into an upsert of the same row.
        if let existing = find(native: native, study: study) { return existing }
        let row = StudyLanguage(nativeLanguage: native, studyLanguage: study, createdAt: now())
        context.insert(row)
        return row
    }

    private func find(native: String, study: String) -> StudyLanguage? {
        var descriptor = FetchDescriptor<StudyLanguage>(
            predicate: #Predicate { $0.nativeLanguage == native && $0.studyLanguage == study }
        )
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    private func fetch(_ id: UUID) -> StudyLanguage? {
        var descriptor = FetchDescriptor<StudyLanguage>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    /// A failed save is logged and the change stays in the context, so this session keeps working;
    /// on the next launch criterion 58 decides from what reached the disk.
    private func save() {
        do {
            try context.save()
        } catch {
            Self.logger.error("Saving study languages failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func reload() {
        let descriptor = FetchDescriptor<StudyLanguage>(sortBy: [SortDescriptor(\.createdAt)])
        do {
            entries = try context.fetch(descriptor).map(StudyLanguageEntry.init)
        } catch {
            Self.logger.error("Reading study languages failed: \(error.localizedDescription, privacy: .public)")
            entries = []
        }
        if let active, let fresh = entries.first(where: { $0.id == active.id }) {
            self.active = fresh
        }
    }
}

/// What the first-run O2 changed in one onboarding (S1), so a later "Continuar" undoes it
/// (`StudyLanguages.choose(native:study:picks:)`). One value per onboarding window.
public struct OnboardingPicks: Sendable, Equatable {
    /// Rows this onboarding created.
    fileprivate var created: Set<UUID> = []
    /// Rows that existed before this onboarding and that it chose, with their `archivedAt` then.
    fileprivate var originalArchivedAt: [UUID: Date?] = [:]

    public init() {}
}
