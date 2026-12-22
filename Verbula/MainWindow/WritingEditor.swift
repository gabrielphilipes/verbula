import AppKit
import SwiftUI
import Writing

/// The J3 editor (`j3b-editor`): an `NSTextView` over the `NSTextStorage` and `UndoManager` of the
/// `WritingDocument`, so typing and Aplicar share one undo stack and the text, the corrections and
/// the undo survive a new view (criterion 22, External behavior). The corrections are drawn as
/// temporary attributes of the layout manager: they never touch the text or the undo stack.
struct WritingEditor: NSViewRepresentable {
    let document: WritingDocument
    let corrections: [Correction]
    let activeID: Correction.ID?
    /// Criterion 28: not editable while "Mais natural" rewrites.
    let isEditable: Bool
    /// The caret moved: the correction under it becomes the active one.
    let caretMoved: (Int) -> Void

    static let font = NSFont.systemFont(ofSize: 14.5)

    func makeCoordinator() -> Coordinator {
        Coordinator(document: document, caretMoved: caretMoved)
    }

    func makeNSView(context: Context) -> NSScrollView {
        // A draft loaded from `UserDefaults` is plain text: it gets the editor's attributes (not an
        // edit of the characters, so not an undo action).
        let storage = document.storage
        storage.setAttributes(Self.attributes, range: NSRange(location: 0, length: storage.length))
        let layoutManager = WavyUnderlineLayoutManager()
        storage.addLayoutManager(layoutManager)
        let container = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        layoutManager.addTextContainer(container)

        let textView = WritingTextView(frame: .zero, textContainer: container)
        textView.delegate = context.coordinator
        textView.allowsUndo = true
        textView.isRichText = false
        textView.importsGraphics = false
        textView.usesFindBar = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.isGrammarCheckingEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.drawsBackground = false
        textView.font = Self.font
        textView.textColor = .labelColor
        textView.textContainerInset = NSSize(width: 32, height: 24)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.defaultParagraphStyle = Self.paragraphStyle
        textView.typingAttributes = Self.attributes
        textView.setAccessibilityLabel(String(localized: "Texto"))
        context.coordinator.textView = textView
        // The `j3b-editor` footer: right below the text, scrolling with it (`j3-longo`).
        textView.footer = NSHostingController(rootView: WritingEditorFooter())
        document.willEdit = { [weak textView] in textView?.breakUndoCoalescing() }

        let scroll = NSScrollView()
        scroll.documentView = textView
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.autohidesScrollers = true
        context.coordinator.layoutManager = layoutManager
        DispatchQueue.main.async { textView.window?.makeFirstResponder(textView) }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.caretMoved = caretMoved
        context.coordinator.draw(corrections, activeID: activeID)
        context.coordinator.textView?.isEditable = isEditable
        // `j3-vazio`: no footer while nothing is written (the placeholder says it).
        (context.coordinator.textView as? WritingTextView)?.showsFooter = !document.text.isEmpty
    }

    static func dismantleNSView(_ scroll: NSScrollView, coordinator: Coordinator) {
        if let layoutManager = coordinator.layoutManager {
            layoutManager.textStorage?.removeLayoutManager(layoutManager)
        }
        coordinator.document.willEdit = nil
    }

    static var attributes: [NSAttributedString.Key: Any] {
        [.font: font, .foregroundColor: NSColor.labelColor, .paragraphStyle: paragraphStyle]
    }

    /// 14.5 pt at about 1.8 line height with a gap between paragraphs, as `j3-b`.
    static let paragraphStyle: NSParagraphStyle = {
        let style = NSMutableParagraphStyle()
        style.lineHeightMultiple = 1.45
        style.paragraphSpacing = 6
        return style
    }()

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        let document: WritingDocument
        var caretMoved: (Int) -> Void
        weak var textView: NSTextView?
        var layoutManager: NSLayoutManager?

        init(document: WritingDocument, caretMoved: @escaping (Int) -> Void) {
            self.document = document
            self.caretMoved = caretMoved
        }

        /// Criterion 22: one undo stack for typing and the document's changes.
        func undoManager(for view: NSTextView) -> UndoManager? {
            document.undoManager
        }

        /// Criterion 35: Tab and ⇧Tab move the focus to the inspector and the toolbar, so the J3 is
        /// usable with the keyboard alone (the editor writes messages, not tab-separated text).
        func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.insertTab(_:)):
                textView.window?.selectNextKeyView(nil)
                return true
            case #selector(NSResponder.insertBacktab(_:)):
                textView.window?.selectPreviousKeyView(nil)
                return true
            default:
                return false
            }
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let textView else { return }
            caretMoved(textView.selectedRange().location)
        }

        /// Criterion 9: a red wavy underline under each correction, the active one on a red tint.
        func draw(_ corrections: [Correction], activeID: Correction.ID?) {
            guard let layoutManager, let storage = layoutManager.textStorage else { return }
            let whole = NSRange(location: 0, length: storage.length)
            layoutManager.removeTemporaryAttribute(.underlineStyle, forCharacterRange: whole)
            layoutManager.removeTemporaryAttribute(.underlineColor, forCharacterRange: whole)
            layoutManager.removeTemporaryAttribute(.backgroundColor, forCharacterRange: whole)
            for correction in corrections where NSMaxRange(correction.range) <= storage.length {
                layoutManager.addTemporaryAttributes([
                    .underlineStyle: NSUnderlineStyle.single.rawValue,
                    .underlineColor: NSColor.systemRed,
                ], forCharacterRange: correction.range)
                if correction.id == activeID {
                    layoutManager.addTemporaryAttribute(
                        .backgroundColor, value: NSColor.systemRed.withAlphaComponent(0.12),
                        forCharacterRange: correction.range
                    )
                }
            }
        }
    }
}

/// "Correções aparecem sublinhadas enquanto você escreve" and the badge of generated text
/// (criterion 13), as the `.muted` line under the text of `j3-b`.
struct WritingEditorFooter: View {
    var body: some View {
        HStack(spacing: 6) {
            Text("Correções aparecem sublinhadas enquanto você escreve")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            GeneratedBadge()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The editor's text view with the footer laid out 20 pt below the last line, inside the scrolled
/// content, so it follows the text and is out of view under a long text.
final class WritingTextView: NSTextView {
    static let footerGap: CGFloat = 20

    var footer: NSHostingController<WritingEditorFooter>? {
        didSet {
            oldValue?.view.removeFromSuperview()
            if let footer { addSubview(footer.view) }
            layoutFooter()
        }
    }

    var showsFooter = true {
        didSet {
            guard showsFooter != oldValue else { return }
            footer?.view.isHidden = !showsFooter
            setFrameSize(frame.size)
        }
    }

    private var footerWidth: CGFloat {
        max(0, bounds.width - 2 * textContainerInset.width - 2 * (textContainer?.lineFragmentPadding ?? 0))
    }

    private var footerHeight: CGFloat {
        guard let footer, showsFooter else { return 0 }
        return footer.sizeThatFits(in: NSSize(width: footerWidth, height: .greatestFiniteMagnitude)).height
    }

    private var usedHeight: CGFloat {
        guard let layoutManager, let textContainer else { return 0 }
        return layoutManager.usedRect(for: textContainer).height
    }

    override func setFrameSize(_ newSize: NSSize) {
        var size = newSize
        if showsFooter, footer != nil {
            let needed = 2 * textContainerInset.height + usedHeight + Self.footerGap + footerHeight
            size.height = max(size.height, needed)
        }
        super.setFrameSize(size)
        layoutFooter()
    }

    override func didChangeText() {
        super.didChangeText()
        setFrameSize(frame.size)
    }

    private func layoutFooter() {
        guard let footer else { return }
        footer.view.frame = NSRect(
            x: textContainerInset.width + (textContainer?.lineFragmentPadding ?? 0),
            y: textContainerInset.height + usedHeight + Self.footerGap,
            width: footerWidth,
            height: footerHeight
        )
    }
}

/// Draws every underline of the editor as the red wavy line of `.sq` (the editor is plain text, so
/// its only underlines are the corrections).
final class WavyUnderlineLayoutManager: NSLayoutManager {
    override func drawUnderline(
        forGlyphRange glyphRange: NSRange,
        underlineType underlineVal: NSUnderlineStyle,
        baselineOffset: CGFloat,
        lineFragmentRect lineRect: NSRect,
        lineFragmentGlyphRange lineGlyphRange: NSRange,
        containerOrigin: NSPoint
    ) {
        guard let container = textContainer(forGlyphAt: glyphRange.location, effectiveRange: nil) else { return }
        let bounds = boundingRect(forGlyphRange: glyphRange, in: container)
        let location = self.location(forGlyphAt: glyphRange.location)
        let baseline = lineRect.minY + location.y + containerOrigin.y
        let y = baseline + 3
        let minX = bounds.minX + containerOrigin.x
        let maxX = bounds.maxX + containerOrigin.x
        let path = NSBezierPath()
        path.lineWidth = 1.3
        let step: CGFloat = 2.5
        var x = minX
        var up = true
        path.move(to: NSPoint(x: x, y: y))
        while x < maxX {
            let next = min(x + step, maxX)
            path.curve(
                to: NSPoint(x: next, y: y),
                controlPoint1: NSPoint(x: x + (next - x) / 2, y: y + (up ? -1.6 : 1.6)),
                controlPoint2: NSPoint(x: x + (next - x) / 2, y: y + (up ? -1.6 : 1.6))
            )
            up.toggle()
            x = next
        }
        NSColor.systemRed.setStroke()
        path.stroke()
    }
}
