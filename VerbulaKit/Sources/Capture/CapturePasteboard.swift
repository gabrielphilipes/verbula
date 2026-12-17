import AppKit
import Foundation

/// Every item and type on a pasteboard, copied into memory so it can be put back (D6, criterion 36).
public struct PasteboardSnapshot: Sendable, Equatable {
    public struct Representation: Sendable, Equatable {
        public let type: String
        public let data: Data

        public init(type: String, data: Data) {
            self.type = type
            self.data = data
        }
    }

    public struct Item: Sendable, Equatable {
        public let representations: [Representation]

        public init(_ representations: [Representation]) {
            self.representations = representations
        }
    }

    public let items: [Item]

    public init(items: [Item]) {
        self.items = items
    }
}

/// The pasteboard as `CaptureFlow` sees it. With ⌃ held, `screencapture -i` puts the image on the
/// pasteboard instead of the file; the flow takes it from there and puts back what was there before.
/// Named apart from S1's selection pasteboard on purpose; the two can be unified later.
@MainActor
public protocol CapturePasteboard: AnyObject {
    /// Changes every time something writes to the pasteboard.
    var changeCount: Int { get }
    /// All items with all their types.
    func snapshot() -> PasteboardSnapshot
    /// Replaces the contents with `snapshot` (all items and types).
    func restore(_ snapshot: PasteboardSnapshot)
    /// Encoded image data (PNG or TIFF) on the pasteboard now, if any.
    func imageData() -> Data?
}

/// `NSPasteboard.general` behind `CapturePasteboard`.
@MainActor
public final class SystemCapturePasteboard: CapturePasteboard {
    /// Marks a write as not worth keeping, so clipboard managers skip it (nspasteboard.org, criterion 37).
    public static let transientType = NSPasteboard.PasteboardType("org.nspasteboard.TransientType")

    private let pasteboard: NSPasteboard

    public init(pasteboard: NSPasteboard = .general) {
        self.pasteboard = pasteboard
    }

    public var changeCount: Int { pasteboard.changeCount }

    public func snapshot() -> PasteboardSnapshot {
        let items = (pasteboard.pasteboardItems ?? []).map { item in
            PasteboardSnapshot.Item(item.types.compactMap { type in
                item.data(forType: type).map { PasteboardSnapshot.Representation(type: type.rawValue, data: $0) }
            })
        }
        return PasteboardSnapshot(items: items)
    }

    public func restore(_ snapshot: PasteboardSnapshot) {
        pasteboard.clearContents()
        guard !snapshot.items.isEmpty else { return }
        let items = snapshot.items.map { item in
            let written = NSPasteboardItem()
            for representation in item.representations {
                written.setData(representation.data, forType: .init(representation.type))
            }
            written.setData(Data(), forType: Self.transientType)
            return written
        }
        pasteboard.writeObjects(items)
    }

    public func imageData() -> Data? {
        pasteboard.data(forType: .png) ?? pasteboard.data(forType: .tiff)
    }
}
