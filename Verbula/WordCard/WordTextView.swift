import AppKit
import Lexicon
import SwiftUI

/// What a text view draws over its words (p1-b, p2-a): the dotted underline of a clickable word,
/// the solid brand underline of a saved one (criterion 28) and the highlight of the word whose card
/// is open (criterion 3). Empty marks draw nothing and make nothing clickable (criterion 2).
struct WordMarks: Equatable {
    var targets: [WordTarget] = []
    var saved: [NSRange] = []
    var active: [NSRange] = []
}

/// `NSTextView` with P2's clickable words (criteria 1-3): it draws `marks` as temporary attributes
/// (nothing changes the text or its layout) and a plain click on a target calls `onWordClick` with
/// the word's rect in the view, where the card is anchored. P1's source field subclasses it; P1's
/// translation column, and later P4 and the J4 detail, use `WordReadingText`.
@MainActor
class WordTextView: NSTextView {
    var marks = WordMarks() {
        didSet {
            if marks != oldValue { applyMarks() }
            if marks.targets != oldValue.targets { wordElements = nil }
        }
    }
    /// Criterion 42: one accessibility element per clickable word, built when VoiceOver asks.
    private var wordElements: [WordAccessibilityElement]?
    var onWordClick: ((WordTarget, NSRect) -> Void)?

    /// `--label-3`, `--brand`, `--accent-tint`, `--accent-strong` of `.doan/assets/macos.css`.
    private static let dottedColor = NSColor.tertiaryLabelColor
    private static let savedColor = NSColor(srgbRed: 0x5B / 255, green: 0x4B / 255, blue: 0xD6 / 255, alpha: 1)
    private static let activeBackground = NSColor.controlAccentColor.withAlphaComponent(0.12)
    private static let activeForeground = NSColor.controlAccentColor.blended(withFraction: 0.18, of: .black) ?? .controlAccentColor

    private static let markKeys: [NSAttributedString.Key] = [.underlineStyle, .underlineColor, .backgroundColor, .foregroundColor]

    func applyMarks() {
        guard let layoutManager, let length = textStorage?.length else { return }
        let whole = NSRange(location: 0, length: length)
        for key in Self.markKeys {
            layoutManager.removeTemporaryAttribute(key, forCharacterRange: whole)
        }
        func valid(_ range: NSRange) -> Bool { NSMaxRange(range) <= length }
        // The underlines are drawn by `draw(_:)`, below the descenders (`.w` of the canvas): an
        // AppKit underline sits on the baseline and breaks around "p", "g" and "y".
        for range in marks.active where valid(range) {
            layoutManager.addTemporaryAttributes(
                [.backgroundColor: Self.activeBackground, .foregroundColor: Self.activeForeground],
                forCharacterRange: range
            )
        }
        needsDisplay = true
        window?.invalidateCursorRects(for: self)
    }

    /// `.w` (1 px dotted `--label-3`, `--accent` when open) and `.w.saved` (1.5 px solid `--brand`)
    /// of `.doan/assets/macos.css`: one unbroken line under each word, below its descenders.
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard let length = textStorage?.length else { return }
        func valid(_ range: NSRange) -> Bool { range.length > 0 && NSMaxRange(range) <= length }
        let saved = marks.saved.filter(valid)
        let active = marks.active.filter(valid)
        for range in marks.targets.flatMap(\.ranges) where valid(range) {
            guard !saved.contains(where: { NSIntersectionRange($0, range).length > 0 }) else { continue }
            let isActive = active.contains { NSIntersectionRange($0, range).length > 0 }
            strokeUnderline(range, color: isActive ? .controlAccentColor : Self.dottedColor, width: 1, dash: [1, 2])
        }
        for range in saved {
            strokeUnderline(range, color: Self.savedColor, width: 1.5, dash: nil)
        }
    }

    /// One line per line fragment of `range`, from its first to its last glyph, `width` thick with
    /// its top just below the font's descender.
    private func strokeUnderline(_ range: NSRange, color: NSColor, width: CGFloat, dash: [CGFloat]?) {
        guard let layoutManager, let textContainer, let textStorage else { return }
        let glyphs = layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
        let origin = textContainerOrigin
        layoutManager.enumerateLineFragments(forGlyphRange: glyphs) { lineRect, _, _, lineGlyphs, _ in
            let part = NSIntersectionRange(glyphs, lineGlyphs)
            guard part.length > 0 else { return }
            let box = layoutManager.boundingRect(forGlyphRange: part, in: textContainer)
            let baseline = lineRect.minY + layoutManager.location(forGlyphAt: part.location).y
            let character = layoutManager.characterIndexForGlyph(at: part.location)
            let font = textStorage.attribute(.font, at: character, effectiveRange: nil) as? NSFont ?? SourceTextField.font
            let y = origin.y + baseline - font.descender + width / 2 + 0.5
            let path = NSBezierPath()
            path.move(to: NSPoint(x: origin.x + box.minX, y: y))
            path.line(to: NSPoint(x: origin.x + box.maxX, y: y))
            path.lineWidth = width
            if let dash {
                path.lineCapStyle = .butt
                path.setLineDash(dash, count: dash.count, phase: 0)
            }
            color.setStroke()
            path.stroke()
        }
    }

    /// The target under `point` (view coordinates), if the point is on its glyphs.
    func target(at point: NSPoint) -> WordTarget? {
        guard !marks.targets.isEmpty, let layoutManager, let textContainer else { return nil }
        let origin = textContainerOrigin
        let inContainer = NSPoint(x: point.x - origin.x, y: point.y - origin.y)
        var fraction: CGFloat = 0
        let glyph = layoutManager.glyphIndex(for: inContainer, in: textContainer, fractionOfDistanceThroughGlyph: &fraction)
        let glyphRect = layoutManager.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: textContainer)
        guard glyphRect.contains(inContainer) else { return nil }
        return WordTarget.at(layoutManager.characterIndexForGlyph(at: glyph), in: marks.targets)
    }

    /// The rect of `range` in view coordinates.
    func rect(for range: NSRange) -> NSRect {
        guard let layoutManager, let textContainer else { return .zero }
        let glyphs = layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
        let rect = layoutManager.boundingRect(forGlyphRange: glyphs, in: textContainer)
        return rect.offsetBy(dx: textContainerOrigin.x, dy: textContainerOrigin.y)
    }

    /// The word of the last plain click, where a ⇧-click starts an expression (criterion 31).
    private var clickAnchor: WordTarget?

    /// A plain single click on a word opens its card; a ⇧-click after it, or a drag over two to
    /// eight words, opens the card of the expression (criterion 31). Anything else (double click,
    /// other modifier keys, a click between words) is the text view's own.
    override func mouseDown(with event: NSEvent) {
        guard let onWordClick, event.clickCount == 1 else {
            super.mouseDown(with: event)
            return
        }
        let modifiers = event.modifierFlags.intersection([.shift, .command, .option, .control])
        let clicked = target(at: convert(event.locationInWindow, from: nil))
        if modifiers == .shift, let clicked, let anchor = clickAnchor, marks.targets.contains(anchor) {
            let first = min(anchor.ranges[0].location, clicked.ranges[0].location)
            let end = max(NSMaxRange(anchor.ranges[anchor.ranges.count - 1]), NSMaxRange(clicked.ranges[clicked.ranges.count - 1]))
            if let expression = WordTarget.expression(covering: NSRange(location: first, length: end - first), in: marks.targets, text: string) {
                open(expression, onWordClick)
                return
            }
        }
        guard modifiers.isEmpty else {
            super.mouseDown(with: event)
            return
        }
        if let clicked, !isDrag(after: event) {
            clickAnchor = clicked
            open(clicked, onWordClick)
            return
        }
        // A drag: the text view selects as always, and the selected words make the expression.
        super.mouseDown(with: event)
        let selection = selectedRange()
        if selection.length > 0,
           let expression = WordTarget.expression(covering: selection, in: marks.targets, text: string) {
            clickAnchor = nil
            open(expression, onWordClick)
        } else if let clicked, selection.length == 0 || clicked.ranges.contains(where: { NSIntersectionRange($0, selection) == selection }) {
            // A shaky click that never left the word.
            clickAnchor = clicked
            open(clicked, onWordClick)
        }
    }

    private func open(_ target: WordTarget, _ onWordClick: (WordTarget, NSRect) -> Void) {
        guard let first = target.ranges.first else { return }
        onWordClick(target, rect(for: first))
    }

    /// Whether the button moves before it is released: the next mouse event, left in the queue for
    /// the text view's own tracking.
    private func isDrag(after event: NSEvent) -> Bool {
        guard let next = window?.nextEvent(
            matching: [.leftMouseUp, .leftMouseDragged],
            until: .distantFuture,
            inMode: .eventTracking,
            dequeue: false
        ) else { return false }
        guard next.type == .leftMouseDragged else { return false }
        let start = event.locationInWindow, now = next.locationInWindow
        return hypot(now.x - start.x, now.y - start.y) > 3
    }

    /// Criterion 1: the pointing hand over a clickable word.
    override func resetCursorRects() {
        super.resetCursorRects()
        for range in marks.targets.flatMap(\.ranges) {
            let rect = rect(for: range).intersection(visibleRect)
            if !rect.isEmpty { addCursorRect(rect, cursor: .pointingHand) }
        }
    }

    /// Criterion 42: VoiceOver sees each clickable word as an element with the action "Abrir card",
    /// which opens its card as a click does.
    override func accessibilityChildren() -> [Any]? {
        let children = super.accessibilityChildren() ?? []
        guard onWordClick != nil, !marks.targets.isEmpty else { return children }
        if wordElements == nil {
            let length = textStorage?.length ?? 0
            wordElements = marks.targets.compactMap { target in
                guard let first = target.ranges.first, NSMaxRange(first) <= length else { return nil }
                return WordAccessibilityElement(target: target, text: string as NSString, in: self)
            }
        }
        return children + (wordElements ?? [])
    }

    /// Opens the card of `target` as a click on it does (the accessibility action).
    fileprivate func openCard(for target: WordTarget) {
        guard let onWordClick, let first = target.ranges.first else { return }
        onWordClick(target, rect(for: first))
    }

    override func mouseMoved(with event: NSEvent) {
        if target(at: convert(event.locationInWindow, from: nil)) != nil {
            NSCursor.pointingHand.set()
        } else {
            super.mouseMoved(with: event)
        }
    }
}

/// A clickable word for VoiceOver (criterion 42): a button named by the word, placed over it, whose
/// press and custom action "Abrir card" open the card.
@MainActor
private final class WordAccessibilityElement: NSAccessibilityElement {
    private nonisolated let target: WordTarget
    private nonisolated(unsafe) weak var textView: WordTextView?

    init(target: WordTarget, text: NSString, in textView: WordTextView) {
        self.target = target
        self.textView = textView
        super.init()
        setAccessibilityParent(textView)
        setAccessibilityRole(.button)
        setAccessibilityLabel(target.ranges.map { text.substring(with: $0) }.joined(separator: " "))
        let union = target.ranges.map { textView.rect(for: $0) }.reduce(NSRect.null) { $0.union($1) }
        // Parent space is the text view's, bottom-left origin.
        setAccessibilityFrameInParentSpace(textView.isFlipped
            ? NSRect(x: union.minX, y: textView.bounds.height - union.maxY, width: union.width, height: union.height)
            : union)
        setAccessibilityCustomActions([
            NSAccessibilityCustomAction(name: String(localized: "Abrir card"), target: self, selector: #selector(open)),
        ])
    }

    override nonisolated func accessibilityPerformPress() -> Bool {
        open()
    }

    @objc private nonisolated func open() -> Bool {
        let target = target
        let textView = textView
        MainActor.assumeIsolated { textView?.openCard(for: target) }
        return true
    }
}

/// Read-only text with P2's clickable words, in P1's 16 pt reading style (the source field's font and
/// line pitch). The text can be selected and copied as before.
struct WordReadingText: NSViewRepresentable {
    let text: String
    let marks: WordMarks
    let accessibilityLabel: String
    /// The clicked word and its rect in `view`.
    let onWordClick: (WordTarget, NSRect, NSView) -> Void

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true

        // TextKit 1: the marks are layout manager temporary attributes.
        let textView = WordTextView(usingTextLayoutManager: false)
        textView.isRichText = false
        textView.isEditable = false
        textView.isSelectable = true
        textView.drawsBackground = false
        textView.font = SourceTextField.font
        textView.textColor = .labelColor
        textView.defaultParagraphStyle = SourceTextField.paragraphStyle
        textView.textContainerInset = NSSize(width: 0, height: SourceTextField.firstLineInset)
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainer?.widthTracksTextView = true
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        scrollView.documentView = textView
        update(textView)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? WordTextView else { return }
        update(textView)
    }

    private func update(_ textView: WordTextView) {
        if textView.string != text {
            textView.textStorage?.setAttributedString(NSAttributedString(string: text, attributes: [
                .font: SourceTextField.font,
                .foregroundColor: NSColor.labelColor,
                .paragraphStyle: SourceTextField.paragraphStyle,
            ]))
            textView.applyMarks()
        }
        textView.marks = marks
        textView.setAccessibilityLabel(accessibilityLabel)
        textView.onWordClick = { [weak textView] target, rect in
            guard let textView else { return }
            onWordClick(target, rect, textView)
        }
    }
}
