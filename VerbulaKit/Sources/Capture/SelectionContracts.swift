import CoreGraphics
import Foundation

/// The app that was in front when the author pressed the shortcut (Shape 1).
public struct SourceApp: Sendable, Equatable {
    public let pid: pid_t
    /// Localized name, kept as `sourceAppName` in the history (criterion 11).
    public let name: String?

    public init(pid: pid_t, name: String?) {
        self.pid = pid
        self.name = name
    }
}

/// Result of asking Accessibility for the selected text of the focused element.
public enum AccessibilityRead: Sendable, Equatable {
    case text(String)
    /// No focused element, no `kAXSelectedTextAttribute`, an AX error or a timeout (`AXError` code).
    case failed(code: Int32)
}

/// Reads `kAXSelectedTextAttribute` of the focused element of an app. Blocking: `SelectionReader`
/// always calls it off the main thread (criterion 39).
public protocol AccessibilityTextReading: Sendable {
    func selectedText(pid: pid_t, messagingTimeout: Float) -> AccessibilityRead
}

/// One keyboard event sent to one process.
public struct KeyStroke: Sendable, Equatable {
    /// Virtual key code (`kVK_ANSI_C` = 8).
    public let keyCode: CGKeyCode
    public let isKeyDown: Bool
    /// Raw `CGEventFlags`; exactly `.maskCommand` for the simulated ⌘C (criterion 4).
    public let flags: UInt64

    public init(keyCode: CGKeyCode, isKeyDown: Bool, flags: UInt64) {
        self.keyCode = keyCode
        self.isKeyDown = isKeyDown
        self.flags = flags
    }

    /// `kVK_ANSI_C`.
    public static let keyC: CGKeyCode = 8

    /// The ⌘C pair: keyDown then keyUp of C, flags exactly `.maskCommand` (no ⌃⌥ of the shortcut).
    public static let commandC: [KeyStroke] = [
        KeyStroke(keyCode: keyC, isKeyDown: true, flags: CGEventFlags.maskCommand.rawValue),
        KeyStroke(keyCode: keyC, isKeyDown: false, flags: CGEventFlags.maskCommand.rawValue),
    ]
}

/// Posts keyboard events to one process only (`CGEvent.postToPid`).
@MainActor
public protocol KeyEventPosting: AnyObject {
    func post(_ stroke: KeyStroke, to pid: pid_t)
}

/// One pasteboard item: every type it carries, in order, with its data.
public struct PasteboardItemSnapshot: Sendable, Equatable {
    public var entries: [Entry]

    public struct Entry: Sendable, Equatable {
        public let type: String
        public let data: Data

        public init(type: String, data: Data) {
            self.type = type
            self.data = data
        }
    }

    public init(entries: [Entry]) {
        self.entries = entries
    }
}

/// Everything on the general pasteboard at one moment: all items, all types (criterion 5).
public struct PasteboardSnapshot: Sendable, Equatable {
    public var items: [PasteboardItemSnapshot]

    public init(items: [PasteboardItemSnapshot]) {
        self.items = items
    }
}

/// The general pasteboard, as `SelectionReader` needs it.
@MainActor
public protocol PasteboardAccess: AnyObject {
    var changeCount: Int { get }
    /// Every type of every item now on the pasteboard.
    var types: [String] { get }
    func snapshot() -> PasteboardSnapshot
    /// Plain text of the pasteboard, if any.
    func string() -> String?
    /// Clears the pasteboard and writes `snapshot` back, adding `extraType` (with empty data) to each
    /// item. An empty snapshot leaves the pasteboard empty.
    func restore(_ snapshot: PasteboardSnapshot, addingType extraType: String)
}

/// The process of the app in front now.
@MainActor
public protocol FrontmostAppProviding: AnyObject {
    var frontmostPID: pid_t? { get }
}
