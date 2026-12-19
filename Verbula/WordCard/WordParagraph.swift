import AppKit
import Lexicon
import SwiftUI

/// A read-only paragraph with P2's clickable words that sizes itself to its text, for texts that
/// sit inside a scroll view already: P4's recognized text and the J4 detail (2a criteria 32, 36).
/// Same marks and click as P1's `WordReadingText`, in the font, colour and line spacing of the place
/// it replaces. Lines fill before wrapping (`lineBreakStrategy = []`), as the canvas draws them.
struct WordParagraph: NSViewRepresentable {
    let text: String
    let font: NSFont
    let color: NSColor
    let lineSpacing: CGFloat
    let marks: WordMarks
    let accessibilityLabel: String
    /// The clicked word and its rect in `view`.
    let onWordClick: (WordTarget, NSRect, NSView) -> Void

    func makeNSView(context: Context) -> WordTextView {
        // TextKit 1: the marks are layout manager temporary attributes, and `sizeThatFits` measures
        // with the view's own layout manager.
        let view = WordTextView(usingTextLayoutManager: false)
        view.isEditable = false
        view.isSelectable = true
        view.isRichText = false
        view.importsGraphics = false
        view.drawsBackground = false
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        view.textContainer?.widthTracksTextView = true
        view.isVerticallyResizable = false
        view.isHorizontallyResizable = false
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return view
    }

    func updateNSView(_ view: WordTextView, context: Context) {
        apply(to: view)
        view.marks = marks
        view.setAccessibilityLabel(accessibilityLabel)
        view.onWordClick = { [weak view] target, rect in
            guard let view else { return }
            onWordClick(target, rect, view)
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView view: WordTextView, context: Context) -> CGSize? {
        guard let layoutManager = view.layoutManager, let container = view.textContainer else { return nil }
        apply(to: view)
        let width = proposal.width ?? NSAttributedString(string: text, attributes: attributes).size().width
        let previous = container.size
        container.size = NSSize(width: width, height: .greatestFiniteMagnitude)
        layoutManager.ensureLayout(for: container)
        let height = layoutManager.usedRect(for: container).height
        container.size = previous
        return CGSize(width: width, height: ceil(height))
    }

    /// Replaces the storage only when the text or its style changed, so an update (a new mark) keeps
    /// the user's selection.
    private func apply(to view: WordTextView) {
        let attributes = self.attributes
        view.typingAttributes = attributes
        guard let storage = view.textStorage else { return }
        let current = storage.length > 0 ? storage.attributes(at: 0, effectiveRange: nil) : [:]
        let unchanged = storage.string == text
            && current[.font] as? NSFont == font
            && current[.foregroundColor] as? NSColor == color
            && (current[.paragraphStyle] as? NSParagraphStyle)?.lineSpacing == lineSpacing
        guard !unchanged else { return }
        storage.setAttributedString(NSAttributedString(string: text, attributes: attributes))
        view.applyMarks()
    }

    private var attributes: [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = lineSpacing
        paragraph.lineBreakStrategy = []
        return [.font: font, .foregroundColor: color, .paragraphStyle: paragraph]
    }
}
