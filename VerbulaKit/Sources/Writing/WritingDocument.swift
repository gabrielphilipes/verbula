import AppKit
import Capabilities
import Foundation
import Lexicon
import Observation

/// One correction the J3 shows: the span of the text (UTF-16, whole text) and what replaces it.
public struct Correction: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let range: NSRange
    public let original: String
    public let replacement: String
    /// Criterion 13: the explanation in the native language, once it arrives.
    public let explanation: String?
    /// Criterion 29: the one new word the correction brings, if any.
    public let newWord: NewWord?

    /// Criterion 29: "Salvar “<palavra>”" shows while the word is not saved in the language.
    public func offersSave(savedKeys: Set<String>) -> Bool {
        guard let newWord else { return false }
        return !savedKeys.contains(newWord.key)
    }
}

/// What the inspector says about the paragraphs (criteria 11, 14-17, 20).
public struct WritingSummary: Sendable, Equatable {
    /// Some paragraph is being corrected (criterion 14).
    public var isCorrecting = false
    /// Some paragraph came back from the model (criteria 15, 20).
    public var hasCorrected = false
    /// Paragraphs not written in the study language (criterion 11).
    public var otherLanguage = 0
    /// Paragraphs beyond the model's context window (criterion 17).
    public var tooLong = 0
    /// Paragraphs whose correction failed (criterion 16).
    public var failed = 0
}

/// The J3 text of one study language (Must never: "Mudar o texto sem pedir", "Sublinhar o lugar
/// errado"). The only owner of the text, its `NSTextStorage` and its `UndoManager`: the editor is a
/// view over them, so typing and the changes made here share one undo stack (criterion 22).
/// Corrections arrive as proposals; only `apply` and `applyAll` change the text, each in one undo
/// action.
@MainActor @Observable
public final class WritingDocument {
    public let pair: LanguagePair
    @ObservationIgnored public let storage = NSTextStorage()
    @ObservationIgnored public let undoManager: UndoManager

    /// The text, kept in step with `storage`.
    public private(set) var text = ""
    /// The visible corrections in text order (criterion 9).
    public private(set) var corrections: [Correction] = []
    public private(set) var summary = WritingSummary()
    /// Criteria 25, 28: "Mais natural" is rewriting; the editor and the corrections wait.
    public private(set) var isRewriting = false
    /// Criterion 27: the last "Mais natural" failed; cleared by the next one or an edit. While it
    /// shows, no correction is shown (`j3-natural-falha`, settled mid-build).
    public private(set) var rewriteFailed = false

    /// Criterion 4 (Q3): the pause after the last keystroke before the changed paragraphs are sent.
    @ObservationIgnored public var pause: Duration = .milliseconds(1500)
    /// Called before the document changes the text, so the editor ends its typing undo group.
    @ObservationIgnored public var willEdit: (() -> Void)?
    /// Criterion 21: called with the text after every change (the draft is saved there).
    @ObservationIgnored public var textDidChange: ((String) -> Void)?

    @ObservationIgnored private let model: WritingModel
    @ObservationIgnored private let isStudyLanguage: @Sendable (String, LanguagePair) -> Bool
    /// What the model said about each paragraph text. A paragraph whose text has an entry is not
    /// sent again; an edit changes its text, so its old entry (and request) goes (criterion 7).
    @ObservationIgnored private var results: [String: ParagraphResult] = [:]
    /// Criterion 13: one explanation request per visible change.
    @ObservationIgnored private var explanations: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var pauseTask: Task<Void, Never>?
    @ObservationIgnored private var suspended = false
    @ObservationIgnored private var rewriteTask: Task<Void, Never>?
    /// Each visible correction's paragraph and change (`locate`).
    @ObservationIgnored private var visibleIndex: [UUID: (paragraph: Paragraph, changeID: UUID)] = [:]
    @ObservationIgnored private var delegate: StorageDelegate?

    public init(
        pair: LanguagePair,
        model: WritingModel,
        undoManager: UndoManager = UndoManager(),
        isStudyLanguage: @escaping @Sendable (String, LanguagePair) -> Bool = ParagraphLanguage.isStudyLanguage
    ) {
        self.pair = pair
        self.model = model
        self.undoManager = undoManager
        self.isStudyLanguage = isStudyLanguage
        let delegate = StorageDelegate { [weak self] in self?.textChanged() }
        self.delegate = delegate
        storage.delegate = delegate
    }

    // MARK: - Editing

    /// Criterion 10: replaces the span with the correction in one undo action. The other
    /// corrections of the paragraph keep pointing at their spans.
    public func apply(_ id: Correction.ID) {
        guard !isRewriting, let (paragraph, change) = locate(id) else { return }
        edit { self.applyChange(change, in: paragraph) }
    }

    /// Criterion 19: every visible correction, from the end of the text to the start, in one undo
    /// action.
    public func applyAll() {
        let ids = corrections.sorted { $0.range.location > $1.range.location }.map(\.id)
        guard !ids.isEmpty, !isRewriting else { return }
        edit {
            for id in ids {
                guard let (paragraph, change) = self.locate(id) else { continue }
                self.applyChange(change, in: paragraph)
            }
        }
    }

    /// Criterion 18: the correction leaves the editor and the list until its paragraph changes.
    public func ignore(_ id: Correction.ID) {
        guard !isRewriting, let changeID = visibleIndex[id]?.changeID else { return }
        for (key, result) in results {
            guard case .corrected(var changes) = result, let index = changes.firstIndex(where: { $0.id == changeID }) else { continue }
            changes.remove(at: index)
            results[key] = .corrected(changes)
        }
        refresh()
    }

    /// Criteria 25-27 (F7.3, Q5): every non-blank paragraph is rewritten in its own session; when
    /// all arrive for the same text (7b) the text becomes the rewritten one, breaks unchanged, in
    /// one undo action, and the corrections run again. A failure, or a paragraph back in another
    /// language, leaves the text as it was.
    /// `actionName` names the undo action in the Edit menu (the package has no strings).
    public func rewrite(tone: WritingTone, actionName: String = "") {
        guard !isRewriting else { return }
        let requested = text
        let paragraphs = Paragraphs.split(requested).filter { !$0.isBlank }
        guard !paragraphs.isEmpty else { return }
        isRewriting = true
        if rewriteFailed {
            rewriteFailed = false
            refresh()
        }
        let model = model
        let pair = pair
        let isStudyLanguage = isStudyLanguage
        rewriteTask = Task { [weak self] in
            let rewritten: [(Paragraph, String)]? = await withTaskGroup(of: (Int, String?).self) { group in
                for (index, paragraph) in paragraphs.enumerated() {
                    group.addTask {
                        let text = try? await model.rewrite(paragraph.text, tone: tone, pair: pair)
                        return (index, text)
                    }
                }
                var results = [String?](repeating: nil, count: paragraphs.count)
                for await (index, text) in group { results[index] = text }
                var pairs: [(Paragraph, String)] = []
                for (paragraph, text) in zip(paragraphs, results) {
                    // One line per paragraph, so the breaks never change.
                    guard let line = text?.components(separatedBy: .newlines).filter({ !$0.isEmpty }).joined(separator: " ")
                        .trimmingCharacters(in: .whitespaces),
                          !line.isEmpty, isStudyLanguage(line, pair)
                    else { return nil }
                    pairs.append((paragraph, line))
                }
                return pairs
            }
            guard !Task.isCancelled else { return }
            self?.finishRewrite(rewritten, requested: requested, actionName: actionName)
        }
    }

    private func finishRewrite(_ rewritten: [(Paragraph, String)]?, requested: String, actionName: String) {
        rewriteTask = nil
        isRewriting = false
        // Criterion 7b: the text changed (another language, erase) since the request: dropped.
        guard text == requested, !suspended else { return }
        guard let rewritten else {
            rewriteFailed = true
            refresh()
            return
        }
        edit {
            for (paragraph, line) in rewritten.reversed() where line != paragraph.text {
                self.replace(paragraph.range, with: line)
            }
            if !actionName.isEmpty { self.undoManager.setActionName(actionName) }
        }
        correctNow()
    }

    private func cancelRewrite() {
        rewriteTask?.cancel()
        rewriteTask = nil
        isRewriting = false
    }

    /// Criterion 30: the corrected paragraph of a visible correction and the `WordTarget` of its
    /// new word, read from the text as it is now.
    public func saveTarget(for id: Correction.ID) -> (text: String, target: WordTarget)? {
        guard let (paragraph, item) = locate(id) else { return nil }
        return WritingSave.target(for: item.change, in: paragraph.text, language: pair.study)
    }

    /// Criterion 21: the saved draft, shown when the document is made. Not an undo action.
    public func load(_ draft: String) {
        storage.replaceCharacters(in: NSRange(location: 0, length: storage.length), with: draft)
        undoManager.removeAllActions()
    }

    /// Criterion 23: after "Apagar todos os dados" nothing of the text comes back: the work in
    /// flight stops, the text is emptied and the undo stack is cleared.
    public func erase() {
        let wasSuspended = suspended
        suspend()
        results = [:]
        storage.replaceCharacters(in: NSRange(location: 0, length: storage.length), with: "")
        pauseTask?.cancel()
        pauseTask = nil
        undoManager.removeAllActions()
        suspended = wasSuspended
        rewriteFailed = false
        refresh()
    }

    // MARK: - Requests

    /// Sends now each non-blank paragraph that changed since it was last sent (criterion 4).
    public func correctNow() {
        pauseTask?.cancel()
        pauseTask = nil
        for paragraph in Paragraphs.split(text) where !paragraph.isBlank && results[paragraph.text] == nil {
            if isStudyLanguage(paragraph.text, pair) {
                request(paragraph.text)
            } else {
                // Criterion 11: never sent; no corrections.
                results[paragraph.text] = .otherLanguage
            }
        }
        refresh()
    }

    /// Criterion 16: "Tentar de novo" asks again only the paragraphs that failed.
    public func retryFailed() {
        for (key, result) in results {
            if case .failed(.failed) = result { results[key] = nil }
        }
        correctNow()
    }

    /// Criterion 16b: the app is active again; the limited paragraphs are asked again.
    public func retryRateLimited() {
        var any = false
        for (key, result) in results {
            if case .failed(.rateLimited) = result {
                results[key] = nil
                any = true
            }
        }
        if any, !suspended { correctNow() }
    }

    /// Criterion 7b: another study language became active. What is in flight is cancelled and
    /// asked again when the language comes back.
    public func suspend() {
        suspended = true
        pauseTask?.cancel()
        pauseTask = nil
        for (key, result) in results {
            if case .pending(_, let task) = result {
                task.cancel()
                results[key] = nil
            }
        }
        explanations.values.forEach { $0.cancel() }
        explanations = [:]
        cancelRewrite()
        refresh()
    }

    /// Criterion 7b: the language is active again; what changed is asked after the pause.
    public func resume() {
        suspended = false
        refresh()
        schedule()
    }

    /// Waits for every request in flight (tests).
    func settle() async {
        while true {
            var tasks = results.values.compactMap { result -> Task<Void, Never>? in
                if case .pending(_, let task) = result { return task }
                return nil
            }
            tasks += explanations.values
            if let rewriteTask { tasks.append(rewriteTask) }
            if tasks.isEmpty { return }
            for task in tasks { await task.value }
        }
    }

    // MARK: - Private

    private func textChanged() {
        text = storage.string
        textDidChange?(text)
        if rewriteFailed { rewriteFailed = false }
        let current = Set(Paragraphs.split(text).map(\.text))
        for (key, result) in results where !current.contains(key) {
            if case .pending(_, let task) = result { task.cancel() }
            results[key] = nil
        }
        refresh()
        schedule()
    }

    private func schedule() {
        pauseTask?.cancel()
        let pause = pause
        pauseTask = Task { [weak self] in
            try? await Task.sleep(for: pause)
            guard !Task.isCancelled else { return }
            self?.correctNow()
        }
    }

    private func request(_ paragraph: String) {
        let token = UUID()
        let model = model
        let pair = pair
        let task = Task { [weak self] in
            let outcome: Result<String, Error>
            do {
                outcome = .success(try await model.correct(paragraph, pair: pair))
            } catch {
                outcome = .failure(error)
            }
            self?.receive(outcome, for: paragraph, token: token)
        }
        results[paragraph] = .pending(token, task)
    }

    /// Criterion 7: an answer for a request that was cancelled or replaced is dropped.
    private func receive(_ outcome: Result<String, Error>, for paragraph: String, token: UUID) {
        guard case .pending(let current, _) = results[paragraph], current == token else { return }
        switch outcome {
        case .success(let answer):
            // Q11: the line breaks never change; a correction never adds one.
            let corrected = answer.components(separatedBy: .newlines).filter { !$0.isEmpty }.joined(separator: " ")
            // Criterion 12: a paragraph that came back in another language gives no changes.
            let changes = isStudyLanguage(corrected, pair)
                ? CorrectionFilter.valid(WritingDiff.changes(from: paragraph, to: corrected, language: pair.study), in: paragraph)
                : []
            results[paragraph] = .corrected(changes.map { change in
                let new = WritingSave.target(for: change, in: paragraph, language: pair.study)
                    .flatMap { found in
                        WritingSave.newWord(original: change.original, replacement: change.replacement, language: pair.study)
                            .map { NewWord(word: $0.word, key: found.target.key) }
                    }
                return ParagraphChange(id: UUID(), change: change, newWord: new)
            })
        case .failure(let error as WritingFailure):
            results[paragraph] = .failed(error)
        case .failure(is CancellationError):
            results[paragraph] = nil
        case .failure:
            results[paragraph] = .failed(.failed)
        }
        refresh()
    }

    private func explain(_ item: ParagraphChange, in paragraph: String) {
        let model = model
        let pair = pair
        let change = item.change
        let id = item.id
        explanations[id] = Task { [weak self] in
            let text = try? await model.explain(change, in: paragraph, pair: pair)
            guard !Task.isCancelled else { return }
            self?.receiveExplanation(text, for: id)
        }
    }

    private func receiveExplanation(_ text: String?, for id: UUID) {
        guard explanations[id] != nil else { return }
        explanations[id] = nil
        for (key, result) in results {
            guard case .corrected(var changes) = result, let index = changes.firstIndex(where: { $0.id == id }) else { continue }
            // A failed explanation is not asked again; the correction stays without it.
            changes[index].explanation = .some(text)
            results[key] = .corrected(changes)
        }
        refresh()
    }

    private func applyChange(_ target: ParagraphChange, in paragraph: Paragraph) {
        guard case .corrected(let changes) = results[paragraph.text] else { return }
        let delta = (target.change.replacement as NSString).length - target.change.range.length
        let newText = (paragraph.text as NSString).replacingCharacters(in: target.change.range, with: target.change.replacement)
        let remaining = changes.compactMap { item -> ParagraphChange? in
            guard item.id != target.id else { return nil }
            guard item.change.range.location > target.change.range.location else { return item }
            var moved = item
            moved.change.range.location += delta
            return moved
        }
        results[newText] = .corrected(remaining)
        let absolute = NSRange(location: paragraph.range.location + target.change.range.location, length: target.change.range.length)
        replace(absolute, with: target.change.replacement)
    }

    /// One undo group; the app names it (`setActionName`), the package has no strings.
    private func edit(_ body: () -> Void) {
        willEdit?()
        undoManager.beginUndoGrouping()
        body()
        undoManager.endUndoGrouping()
    }

    /// Changes the text and registers the inverse change on the shared undo stack.
    private func replace(_ range: NSRange, with string: String) {
        let old = (storage.string as NSString).substring(with: range)
        storage.replaceCharacters(in: range, with: string)
        let changed = NSRange(location: range.location, length: (string as NSString).length)
        undoManager.registerUndo(withTarget: self) { document in
            MainActor.assumeIsolated {
                document.willEdit?()
                document.replace(changed, with: old)
            }
        }
    }

    /// The paragraph a visible correction is in, by its place in the text: two paragraphs with the
    /// same text share their changes but each shows (and applies) its own correction.
    private func locate(_ id: Correction.ID) -> (Paragraph, ParagraphChange)? {
        guard let (paragraph, changeID) = visibleIndex[id],
              case .corrected(let changes) = results[paragraph.text],
              let change = changes.first(where: { $0.id == changeID })
        else { return nil }
        return (paragraph, change)
    }

    /// The id of a change shown in the `occurrence`-th paragraph with the same text.
    private static func visibleID(_ id: UUID, occurrence: Int) -> UUID {
        guard occurrence > 0 else { return id }
        var bytes = id.uuid
        bytes.15 ^= UInt8(truncatingIfNeeded: occurrence)
        bytes.14 ^= UInt8(truncatingIfNeeded: occurrence >> 8) ^ 0x5A
        return UUID(uuid: bytes)
    }

    private func refresh() {
        var visible: [Correction] = []
        var index: [UUID: (Paragraph, UUID)] = [:]
        var occurrences: [String: Int] = [:]
        var changeIDs = Set<UUID>()
        var summary = WritingSummary()
        for paragraph in Paragraphs.split(text) {
            switch results[paragraph.text] {
            case .corrected(let changes):
                summary.hasCorrected = true
                let occurrence = occurrences[paragraph.text, default: 0]
                occurrences[paragraph.text] = occurrence + 1
                for item in changes {
                    let id = Self.visibleID(item.id, occurrence: occurrence)
                    index[id] = (paragraph, item.id)
                    changeIDs.insert(item.id)
                    visible.append(Correction(
                        id: id,
                        range: NSRange(location: paragraph.range.location + item.change.range.location, length: item.change.range.length),
                        original: item.change.original,
                        replacement: item.change.replacement,
                        explanation: item.explanation ?? nil,
                        newWord: item.newWord
                    ))
                    if item.explanation == nil, explanations[item.id] == nil, !suspended {
                        explain(item, in: paragraph.text)
                    }
                }
            case .pending: summary.isCorrecting = true
            case .otherLanguage: summary.otherLanguage += 1
            case .failed(.tooLong): summary.tooLong += 1
            case .failed(.failed): summary.failed += 1
            case .failed(.rateLimited), nil: break
            }
        }
        // Explanations of corrections that left (applied, ignored, edited) stop.
        // `j3-natural-falha`: after a failed "Mais natural" only the failure line shows.
        if rewriteFailed {
            visible = []
            index = [:]
            changeIDs = []
        }
        visibleIndex = index
        for (id, task) in explanations where !changeIDs.contains(id) {
            task.cancel()
            explanations[id] = nil
        }
        if corrections != visible { corrections = visible }
        if self.summary != summary { self.summary = summary }
    }
}

struct ParagraphChange {
    let id: UUID
    var change: TextChange
    var newWord: NewWord?
    /// `nil` until asked; `.some(nil)` when the explanation failed.
    var explanation: String?? = nil
}

enum ParagraphResult {
    case pending(UUID, Task<Void, Never>)
    case corrected([ParagraphChange])
    case otherLanguage
    case failed(WritingFailure)
}

/// Tells the document when the characters changed, whoever changed them (typing, undo, `apply`).
@MainActor
private final class StorageDelegate: NSObject, NSTextStorageDelegate {
    let changed: @MainActor () -> Void

    init(changed: @escaping @MainActor () -> Void) {
        self.changed = changed
    }

    nonisolated func textStorage(
        _ textStorage: NSTextStorage,
        didProcessEditing editedMask: NSTextStorageEditActions,
        range editedRange: NSRange,
        changeInLength delta: Int
    ) {
        guard editedMask.contains(.editedCharacters) else { return }
        MainActor.assumeIsolated { self.changed() }
    }
}

/// Criterion 20 (Q12-5): what the J3 subtitle says.
public enum SuggestionCount: Sendable, Equatable {
    /// Nothing was corrected yet: no subtitle.
    case hidden
    /// "Nenhuma sugestão" (`j3-sem-erros`).
    case none
    /// "<n> sugestões" / "1 sugestão": the visible corrections.
    case some(Int)

    public init(visible: Int, summary: WritingSummary) {
        if visible > 0 {
            self = .some(visible)
        } else {
            self = summary.hasCorrected ? .none : .hidden
        }
    }
}
