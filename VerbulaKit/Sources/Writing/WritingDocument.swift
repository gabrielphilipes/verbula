import AppKit
import Capabilities
import Foundation
import Observation

/// One correction the J3 shows: the span of the text (UTF-16, whole text) and what replaces it.
public struct Correction: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let range: NSRange
    public let original: String
    public let replacement: String
}

/// The J3 text of one study language (Must never: "Mudar o texto sem pedir", "Sublinhar o lugar
/// errado"). The only owner of the text, its `NSTextStorage` and its `UndoManager`: the editor is a
/// view over them, so typing and the changes made here share one undo stack (criterion 22).
/// Corrections arrive as proposals; only `apply` changes the text, in one undo action.
@MainActor @Observable
public final class WritingDocument {
    public let pair: LanguagePair
    @ObservationIgnored public let storage = NSTextStorage()
    @ObservationIgnored public let undoManager: UndoManager

    /// The text, kept in step with `storage`.
    public private(set) var text = ""
    /// The visible corrections in text order (criterion 9).
    public private(set) var corrections: [Correction] = []

    /// Criterion 4 (Q3): the pause after the last keystroke before the changed paragraphs are sent.
    @ObservationIgnored public var pause: Duration = .milliseconds(1500)

    @ObservationIgnored private let model: WritingModel
    /// What the model said about each paragraph text. A paragraph whose text has an entry is not
    /// sent again; an edit changes its text, so its old entry (and request) goes (criterion 7).
    @ObservationIgnored private var results: [String: ParagraphResult] = [:]
    @ObservationIgnored private var pauseTask: Task<Void, Never>?
    @ObservationIgnored private var delegate: StorageDelegate?
    /// Called before the document changes the text, so the editor ends its typing undo group.
    @ObservationIgnored public var willEdit: (() -> Void)?

    public init(pair: LanguagePair, model: WritingModel, undoManager: UndoManager = UndoManager()) {
        self.pair = pair
        self.model = model
        self.undoManager = undoManager
        let delegate = StorageDelegate { [weak self] in self?.textChanged() }
        self.delegate = delegate
        storage.delegate = delegate
    }

    /// Whether some paragraph is being corrected.
    public private(set) var isCorrecting = false

    // MARK: - Editing

    /// Criterion 10: replaces the span with the correction in one undo action. The other
    /// corrections of the paragraph keep pointing at their spans.
    public func apply(_ id: Correction.ID) {
        guard let (paragraph, change) = locate(id) else { return }
        edit { self.applyChange(change, in: paragraph) }
    }

    /// Criterion 7b: another study language became active. What is in flight is cancelled and
    /// asked again when the language comes back.
    public func suspend() {
        pauseTask?.cancel()
        pauseTask = nil
        for (text, result) in results {
            if case .pending(_, let task) = result {
                task.cancel()
                results[text] = nil
            }
        }
        refresh()
    }

    /// Criterion 7b: the language is active again; what changed is asked after the pause.
    public func resume() {
        schedule()
    }

    /// Sends now each non-blank paragraph that changed since it was last sent (criterion 4).
    public func correctNow() {
        pauseTask?.cancel()
        pauseTask = nil
        for paragraph in Paragraphs.split(text) where !paragraph.isBlank && results[paragraph.text] == nil {
            request(paragraph.text)
        }
        refresh()
    }

    /// Waits for every request in flight (tests).
    func settle() async {
        while true {
            let tasks = results.values.compactMap { result -> Task<Void, Never>? in
                if case .pending(_, let task) = result { return task }
                return nil
            }
            if tasks.isEmpty { return }
            for task in tasks { await task.value }
        }
    }

    // MARK: - Private

    private func textChanged() {
        text = storage.string
        let current = Set(Paragraphs.split(text).map(\.text))
        for (text, result) in results where !current.contains(text) {
            if case .pending(_, let task) = result { task.cancel() }
            results[text] = nil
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
        case .success(let corrected):
            let changes = CorrectionFilter.valid(
                WritingDiff.changes(from: paragraph, to: corrected, language: pair.study),
                in: paragraph
            )
            results[paragraph] = .corrected(changes.map { ParagraphChange(id: UUID(), change: $0) })
        case .failure(let error as WritingFailure):
            results[paragraph] = .failed(error)
        case .failure(is CancellationError):
            results[paragraph] = nil
        case .failure:
            results[paragraph] = .failed(.failed)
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

    private func locate(_ id: Correction.ID) -> (Paragraph, ParagraphChange)? {
        for paragraph in Paragraphs.split(text) {
            guard case .corrected(let changes) = results[paragraph.text],
                  let change = changes.first(where: { $0.id == id })
            else { continue }
            return (paragraph, change)
        }
        return nil
    }

    private func refresh() {
        var visible: [Correction] = []
        for paragraph in Paragraphs.split(text) {
            guard case .corrected(let changes) = results[paragraph.text] else { continue }
            for item in changes {
                visible.append(Correction(
                    id: item.id,
                    range: NSRange(location: paragraph.range.location + item.change.range.location, length: item.change.range.length),
                    original: item.change.original,
                    replacement: item.change.replacement
                ))
            }
        }
        corrections = visible
        isCorrecting = results.values.contains { if case .pending = $0 { true } else { false } }
    }
}

struct ParagraphChange {
    let id: UUID
    var change: TextChange
}

enum ParagraphResult {
    case pending(UUID, Task<Void, Never>)
    case corrected([ParagraphChange])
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
