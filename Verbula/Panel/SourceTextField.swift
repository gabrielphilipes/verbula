import AppKit
import Lexicon
import SwiftUI

/// Lets `PanelController` focus the source field, which lives inside the SwiftUI hierarchy.
/// A focus request made before the text view is in the window is kept and applied on attach.
@MainActor
final class SourceFieldHandle {
    fileprivate weak var textView: PasteAwareTextView?
    private var wantsFocus = false
    /// Text set before the text view was in the window; applied on attach.
    private var pendingText: String?
    /// Called right before the field writes to the general pasteboard (⌘C, ⌘X).
    var onWritePasteboard: (() -> Void)?

    /// Replaces the field's text without a change notification; the caller tells the controller.
    func setText(_ text: String) {
        guard let textView else {
            pendingText = text
            return
        }
        pendingText = nil
        textView.string = text
        textView.setSelectedRange(NSRange(location: (text as NSString).length, length: 0))
        textView.scrollRangeToVisible(textView.selectedRange())
    }

    func focus() {
        guard let textView, let window = textView.window else {
            wantsFocus = true
            return
        }
        wantsFocus = false
        window.makeFirstResponder(textView)
    }

    fileprivate func attached(_ textView: PasteAwareTextView) {
        self.textView = textView
        if let pendingText { setText(pendingText) }
        if wantsFocus { focus() }
    }
}

/// Multi-line source field of P1. Every change goes to `onChange(text, pasted)`.
///
/// Paste detection: the field is an `NSTextView` subclass that raises a flag around every
/// insertion that reads from a pasteboard (`paste:`, `pasteAsPlainText:`, `pasteAsRichText:`,
/// `readSelection(from:type:)`, which also covers drag and drop and Services). AppKit posts
/// `textDidChange` synchronously inside that insertion, so the delegate reads the flag for exactly
/// the change the paste produced. Typing, dictation and input methods never raise it.
struct SourceTextField: NSViewRepresentable {
    let handle: SourceFieldHandle
    let accessibilityLabel: String
    let onChange: @MainActor (String, Bool) -> Void
    /// Clickable words of the text when it is in the study language (2a criteria 1-3).
    var marks = WordMarks()
    /// The clicked word and its rect in the text view.
    var onWordClick: ((WordTarget, NSRect, NSView) -> Void)?

    func makeCoordinator() -> Coordinator {
        Coordinator(onChange: onChange)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true

        // TextKit 1 from the start: the word marks of phase 2a are layout manager temporary
        // attributes, and reaching `layoutManager` later would switch the view mid-life.
        let textView = PasteAwareTextView(usingTextLayoutManager: false)
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.isEditable = true
        textView.isSelectable = true
        textView.drawsBackground = false
        textView.font = SourceTextField.font
        textView.textColor = .labelColor
        textView.insertionPointColor = .controlAccentColor
        textView.defaultParagraphStyle = SourceTextField.paragraphStyle
        textView.typingAttributes = [
            .font: SourceTextField.font,
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: SourceTextField.paragraphStyle,
        ]
        textView.textContainerInset = NSSize(width: 0, height: SourceTextField.firstLineInset)
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainer?.widthTracksTextView = true
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.delegate = context.coordinator
        textView.setAccessibilityLabel(accessibilityLabel)
        textView.onAttach = { [weak handle] view in handle?.attached(view) }
        textView.onWritePasteboard = { [weak handle] in handle?.onWritePasteboard?() }

        scrollView.documentView = textView
        handle.attached(textView)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.onChange = onChange
        scrollView.documentView?.setAccessibilityLabel(accessibilityLabel)
        guard let textView = scrollView.documentView as? PasteAwareTextView else { return }
        textView.marks = marks
        textView.onWordClick = onWordClick.map { onWordClick in
            { [weak textView] target, rect in
                guard let textView else { return }
                onWordClick(target, rect, textView)
            }
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var onChange: @MainActor (String, Bool) -> Void

        init(onChange: @escaping @MainActor (String, Bool) -> Void) {
            self.onChange = onChange
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? PasteAwareTextView else { return }
            let pasted = textView.takePasteFlag()
            // While an input method composes (dead keys for accents), wait for the committed text.
            guard !textView.hasMarkedText() else { return }
            onChange(textView.string, pasted)
        }
    }

    /// SF Pro 16 pt with the canvas line height (1.6, a 25.6 pt line pitch). The extra space goes
    /// between lines, and `firstLineInset` stands for the CSS half-leading above the first line.
    static let font = NSFont.systemFont(ofSize: 16)
    private static let lineSpacing: CGFloat = 16 * 1.6 - NSLayoutManager().defaultLineHeight(for: font)
    static let firstLineInset: CGFloat = 3
    static let paragraphStyle: NSParagraphStyle = {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = lineSpacing
        return style
    }()
}

/// `NSTextView` that knows when a change comes from a pasteboard, routes Esc to the panel and
/// handles the editing shortcuts itself (an `LSUIElement` app with a non-activating panel cannot
/// rely on the main menu's Edit items to deliver ⌘V).
@MainActor
final class PasteAwareTextView: WordTextView {
    var onAttach: ((PasteAwareTextView) -> Void)?
    var onWritePasteboard: (() -> Void)?
    private var pasteFlag = false

    override func copy(_ sender: Any?) {
        onWritePasteboard?()
        super.copy(sender)
    }

    override func cut(_ sender: Any?) {
        onWritePasteboard?()
        super.cut(sender)
    }

    /// Read and clear the flag; called from `textDidChange`.
    func takePasteFlag() -> Bool {
        defer { pasteFlag = false }
        return pasteFlag
    }

    private func fromPasteboard<T>(_ insert: () -> T) -> T {
        pasteFlag = true
        defer { pasteFlag = false }
        return insert()
    }

    override func paste(_ sender: Any?) {
        fromPasteboard { super.paste(sender) }
    }

    override func pasteAsPlainText(_ sender: Any?) {
        fromPasteboard { super.pasteAsPlainText(sender) }
    }

    override func pasteAsRichText(_ sender: Any?) {
        fromPasteboard { super.pasteAsRichText(sender) }
    }

    override func readSelection(from pboard: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool {
        fromPasteboard { super.readSelection(from: pboard, type: type) }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil { onAttach?(self) }
    }

    /// Tab and ⇧Tab leave the field instead of typing a tab (criterion 20).
    override func insertTab(_ sender: Any?) {
        window?.selectNextKeyView(self)
    }

    override func insertBacktab(_ sender: Any?) {
        window?.selectPreviousKeyView(self)
    }

    /// NSTextView maps Esc to completion; in P1 it closes the panel (criterion 9).
    override func cancelOperation(_ sender: Any?) {
        if hasMarkedText() {
            unmarkText()
            return
        }
        window?.cancelOperation(sender)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.type == .keyDown, window?.firstResponder === self else {
            return super.performKeyEquivalent(with: event)
        }
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        let key = event.charactersIgnoringModifiers?.lowercased()
        switch (flags, key) {
        case ([.command], "v"): paste(nil)
        case ([.command, .option, .shift], "v"): pasteAsPlainText(nil)
        case ([.command], "c"): copy(nil)
        case ([.command], "x"): cut(nil)
        case ([.command], "a"): selectAll(nil)
        case ([.command], "z"): undoManager?.undo()
        case ([.command, .shift], "z"): undoManager?.redo()
        default: return super.performKeyEquivalent(with: event)
        }
        return true
    }
}
